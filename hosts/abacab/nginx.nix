# Nginx on abacab — vhosts from the Ubuntu site files in ../../nginx-conf/.
# TLS: one ACME cert per hostname (isolated renewals).
# Proxy/alias paths are unchanged from those configs.
{ config, lib, pkgs, ... }:
let
  t3Domain = "t3.hammerpot.dev";
  tailnetAddress = "100.120.61.10";
  t3Host = "abacab.taila8a640.ts.net";
  t3CertificateDirectory = "nginx-t3-tailnet";
  # NGINX evaluates the configured server name at handshake time, so public
  # sites can start even if Tailscale hasn't issued the private certificate yet.
  t3Certificate = "/var/lib/${t3CertificateDirectory}/$server_name.pem";
  t3Backends = {
    abacab = {
      label = "Abacab";
      port = 8443;
      upstream = "${tailnetAddress}:3773";
    };
    roundabout-cli = {
      label = "Roundabout CLI";
      port = 8444;
      upstream = "100.67.7.114:3773";
      sshTarget = "roundabout";
    };
    custard = {
      label = "Custard";
      port = 8445;
      upstream = "100.71.39.67:3773";
      sshTarget = "custard";
    };
    crack = {
      label = "Crack";
      upstream = "100.87.123.57:3774";
      sshTarget = "crack";
      sshT3 = "/home/ubuntu/.t3-potter/bin/t3";
      sshBaseDir = "/home/ubuntu/.t3-potter";
    };
    flying = {
      label = "Flying";
      port = 8446;
      upstream = "100.106.203.73:3773";
      sshTarget = "flying";
    };
    geo-imac = {
      label = "George’s iMac";
      port = 8447;
      upstream = "100.96.247.64:3773";
      sshTarget = "potter@georges-imac";
      sshT3 = "/Users/potter/.local/bin/t3";
    };
    hammerpot = {
      label = "Hammerpot";
      port = 8448;
      upstream = "100.109.191.111:3773";
      sshTarget = "hammerpot";
      sshT3 = "/home/ubuntu/.local/bin/t3";
    };
    roundabout-gui = {
      label = "Roundabout Desktop";
      port = 8449;
      upstream = "100.67.7.114:3774";
      sshTarget = "roundabout";
      sshBaseDir = "/home/potter/.t3-desktop";
    };
  };
  t3Hostnames = [ t3Domain ] ++ map (name: "${name}.${t3Domain}") (lib.attrNames t3Backends);
  t3DirectorySocket = "/run/t3-directory.sock";
  t3DirectoryConfig = pkgs.writeText "t3-directory.json" (builtins.toJSON {
    origin = "https://${t3Domain}";
    environments = lib.mapAttrs (name: backend: {
      inherit (backend) label upstream;
      sshTarget = backend.sshTarget or null;
      sshT3 = backend.sshT3 or "t3";
      sshBaseDir = backend.sshBaseDir or null;
      url = "https://${name}.${t3Domain}";
    }) t3Backends;
  });
  t3ProxyLocation = { authority, upstream, stripCookies ? false }: {
    proxyPass = "http://${upstream}";
    proxyWebsockets = true;
    recommendedProxySettings = false;
    extraConfig = ''
      proxy_set_header Host ${authority};
      proxy_set_header X-Forwarded-Host ${authority};
      proxy_set_header X-Forwarded-Proto $scheme;
      proxy_set_header X-Forwarded-For $remote_addr;
      proxy_buffering off;
      proxy_read_timeout 1h;
      ${lib.optionalString stripCookies ''
        # Browser cookies span the old ports on the shared hostname.
        proxy_set_header Cookie "";
        proxy_hide_header Set-Cookie;
      ''}
    '';
  };
  t3TailnetListen = [ { addr = tailnetAddress; port = 443; ssl = true; } ];
  t3PrivateHosts = lib.mapAttrs' (
    name: { upstream, ... }:
    let
      hostname = "${name}.${t3Domain}";
    in
    lib.nameValuePair hostname {
      onlySSL = true;
      listen = t3TailnetListen;
      useACMEHost = hostname;
      extraConfig = ''
        access_log off;
        client_max_body_size 64m;
      '';
      locations."/" = t3ProxyLocation { authority = hostname; inherit upstream; };
    }
  ) t3Backends;
  # Public HTTP serves the ACME webroot. The application vhosts only use the
  # Tailscale destination address, so they can use standard HTTPS port 443.
  t3ChallengeHosts = lib.listToAttrs (map (
    hostname: lib.nameValuePair "t3-acme-${hostname}" {
      serverName = hostname;
      enableACME = true;
      # Reject public TLS before Nginx can present another site's certificate.
      rejectSSL = true;
      locations."/".return = "404";
    }
  ) t3Hostnames);
  t3LegacyHosts = lib.mapAttrs' (
    name: { port, upstream, ... }:
    let
      authority = "${t3Host}:${toString port}";
    in
    lib.nameValuePair "t3-${name}" {
      serverName = t3Host;
      onlySSL = true;
      # The firewall allows these ports only on Tailscale. A wildcard listen
      # lets NGINX start before tailscale0 has its addresses.
      listen = map (addr: { inherit addr port; ssl = true; }) [ "0.0.0.0" "[::]" ];
      sslCertificate = t3Certificate;
      sslCertificateKey = t3Certificate;
      extraConfig = ''
        ssl_certificate_cache max=2 valid=5m;
        access_log off;
        allow 100.64.0.0/10;
        allow fd7a:115c:a1e0::/48;
        deny all;
        client_max_body_size 64m;
      '';
      locations."/" = t3ProxyLocation {
        inherit authority upstream;
        stripCookies = name != "abacab";
      };
    }
  ) (lib.filterAttrs (_: backend: backend ? port) t3Backends);
in
{
  networking.firewall.allowedTCPPorts = [
    80
    443
  ];

  security.acme = {
    acceptTerms = true;
    defaults.email = "acme@hammerpot.dev";
  };

  services.dnsmasq = {
    enable = true;
    resolveLocalQueries = false;
    settings = {
      listen-address = tailnetAddress;
      # Pick up the Tailscale address whenever it appears, even after startup.
      bind-dynamic = true;
      no-hosts = true;
      no-resolv = true;
      local = "/${t3Domain}/";
      host-record = map (hostname: "${hostname},${tailnetAddress}") t3Hostnames;
    };
  };

  systemd.sockets.t3-directory = {
    wantedBy = [ "sockets.target" ];
    socketConfig = {
      ListenStream = t3DirectorySocket;
      SocketGroup = config.services.nginx.group;
      SocketMode = "0660";
    };
  };
  systemd.services.t3-directory = {
    description = "T3 environment directory and pairing links";
    path = [ config.services.tailscale.package pkgs.openssh pkgs.t3code ];
    environment.HOME = config.users.users.potter.home;
    serviceConfig = {
      User = "potter";
      ExecStart = "${lib.getExe pkgs.nodejs} ${./t3-directory.mjs} ${t3DirectoryConfig}";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = "read-only";
      ReadWritePaths = [ "-${config.users.users.potter.home}/.t3" ];
      UMask = "0077";
    };
  };

  systemd.timers.nginx-t3-tailnet-cert = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "12h";
    };
  };

  systemd.services.nginx-t3-tailnet-cert = {
    description = "Refresh the Tailscale certificate for T3 Code";
    wants = [ "tailscaled.service" ];
    after = [ "tailscaled.service" ];
    path = [ config.services.tailscale.package pkgs.diffutils ];
    serviceConfig = {
      Type = "oneshot";
      TimeoutStartSec = "5min";
      Restart = "on-failure";
      RestartSec = "15min";
      Group = config.services.nginx.group;
      StateDirectory = t3CertificateDirectory;
      StateDirectoryMode = "0750";
      UMask = "0077";
    };
    script = ''
      tailscale wait --timeout=45s
      temp=$(mktemp -d "$STATE_DIRECTORY/.refresh.XXXXXX")
      trap 'rm -rf -- "$temp"' EXIT
      tailscale cert --cert-file "$temp/cert.pem" --key-file "$temp/key.pem" ${lib.escapeShellArg t3Host}
      cat "$temp/cert.pem" "$temp/key.pem" > "$temp/bundle.pem"
      if ! cmp -s "$temp/bundle.pem" "$STATE_DIRECTORY/${t3Host}.pem"; then
        chmod 0640 "$temp/bundle.pem"
        mv -fT "$temp/bundle.pem" "$STATE_DIRECTORY/${t3Host}.pem"
      fi
    '';
  };

  services.nginx = lib.recursiveUpdate {
    enable = true;
    recommendedTlsSettings = true;
    recommendedProxySettings = true;
    recommendedGzipSettings = true;
    recommendedOptimisation = true;

    virtualHosts.${t3Domain} = {
      onlySSL = true;
      listen = t3TailnetListen;
      useACMEHost = t3Domain;
      extraConfig = ''
        access_log off;
        client_max_body_size 1k;
      '';
      locations."/" = {
        proxyPass = "http://unix:${t3DirectorySocket}:";
        recommendedProxySettings = false;
        extraConfig = ''
          proxy_set_header Host ${t3Domain};
          proxy_set_header X-Tailnet-Peer $remote_addr;
          proxy_next_upstream off;
        '';
      };
    };

    virtualHosts.t3-tailnet-default = {
      serverName = "_";
      default = true;
      rejectSSL = true;
      listen = t3TailnetListen;
    };

    virtualHosts."24fire.hammerpot.dev" = {
      forceSSL = true;
      enableACME = true;
    };

    virtualHosts."24fire.nailington.net" = {
      forceSSL = true;
      enableACME = true;
    };

    virtualHosts."jellyfin.nailington.net" = {
      forceSSL = true;
      enableACME = true;
      # extraConfig = ''
      #   client_max_body_size 20M;
      #   add_header X-Content-Type-Options "nosniff";
      #   add_header Permissions-Policy "accelerometer=(), ambient-light-sensor=(), battery=(), bluetooth=(), camera=(), clipboard-read=(), display-capture=(), document-domain=(), encrypted-media=(), gamepad=(), geolocation=(), gyroscope=(), hid=(), idle-detection=(), interest-cohort=(), keyboard-map=(), local-fonts=(), magnetometer=(), microphone=(), payment=(), publickey-credentials-get=(), serial=(), sync-xhr=(), usb=(), xr-spatial-tracking=()" always;
      #   add_header Content-Security-Policy "default-src https: data: blob: ; img-src 'self' https://* ; style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline' https://www.gstatic.com https://www.youtube.com blob:; worker-src 'self' blob:; connect-src 'self'; object-src 'none'; font-src 'self'";
      # '';
      # locations."/" = {
      #   proxyPass = "http://127.0.0.1:8096";
      #   extraConfig = ''
      #     proxy_set_header X-Forwarded-Protocol $scheme;
      #     proxy_set_header X-Forwarded-Host $http_host;
      #     proxy_buffering off;
      #   '';
      # };
      # locations."/socket" = {
      #   proxyPass = "http://127.0.0.1:8096";
      #   proxyWebsockets = true;
      #   extraConfig = ''
      #     proxy_set_header X-Forwarded-Protocol $scheme;
      #     proxy_set_header X-Forwarded-Host $http_host;
      #   '';
      # };
    };

    virtualHosts."ftc.hammerpot.dev" = {
      forceSSL = true;
      enableACME = true;
      extraConfig = ''
        client_max_body_size 300M;
        add_header X-Frame-Options DENY;
        add_header X-Content-Type-Options nosniff;
        add_header X-XSS-Protection "1; mode=block";
        add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
      '';
      locations."/" = {
        proxyPass = "http://127.0.0.53:8102";
        proxyWebsockets = true;
        extraConfig = ''
          proxy_set_header X-Forwarded-Host $server_name;
          proxy_cache_bypass $http_upgrade;
        '';
      };
      # locations."/voxy" = {
      #   extraConfig = ''
      #     alias /home/root/ftc3/webserve/ts;
      #     add_header Content-disposition "attachment";
      #   '';
      # };
    };

    virtualHosts."hammerfish.nailington.net" = {
      forceSSL = true;
      enableACME = true;
      extraConfig = ''
        client_max_body_size 300M;
        add_header X-Frame-Options DENY;
        add_header X-Content-Type-Options nosniff;
        add_header X-XSS-Protection "1; mode=block";
        add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
      '';
      locations."/" = {
        proxyPass = "http://127.0.0.53:8103";
        proxyWebsockets = true;
        extraConfig = ''
          proxy_set_header X-Forwarded-Host $server_name;
          proxy_cache_bypass $http_upgrade;
        '';
      };
    };

    virtualHosts."git.hammerpot.dev" = {
      forceSSL = true;
      enableACME = true;
      # extraConfig = ''
      #   client_max_body_size 300M;
      #   add_header X-Frame-Options DENY;
      #   add_header X-Content-Type-Options nosniff;
      #   add_header X-XSS-Protection "1; mode=block";
      #   add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
      # '';
      # locations."/" = {
      #   proxyPass = "http://127.0.0.1:3000";
      #   proxyWebsockets = true;
      #   extraConfig = ''
      #     proxy_set_header X-Forwarded-Host $server_name;
      #     proxy_cache_bypass $http_upgrade;
      #   '';
      # };
    };
  } {
    virtualHosts = t3PrivateHosts // t3ChallengeHosts // t3LegacyHosts;
  };
}
