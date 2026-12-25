{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.potter.ssh;

  loginKeys = import ../../lib/ssh-login-keys.nix;

  # Public keys for potter and root, fetched at login so new GitHub keys work
  # without a rebuild. No GitHub PAT or age decryption is needed.
  githubKeys = pkgs.writeShellScript "github-authorized-keys" ''
    set -u
    user="''${1:-}"
    case "$user" in
      potter|root) ;;
      *) exit 0 ;;
    esac
    # Best-effort: never fail closed if GitHub/DNS is unreachable (static keys still apply).
    for gh_user in ${lib.escapeShellArgs cfg.githubUsers}; do
      ${pkgs.curl}/bin/curl -fsSL --max-time 10 \
        -H "Accept: application/vnd.github+json" \
        -H "X-GitHub-Api-Version: 2026-03-10" \
        "https://github.com/''${gh_user}.keys" || true
    done
  '';

  hostUserAge = ../../secrets/ssh/${config.networking.hostName}/id_ed25519.age;
  haveHostSecret = builtins.pathExists hostUserAge;
  hostUserPub = ../../secrets/ssh/${config.networking.hostName}/id_ed25519.pub;
in
{
  options.potter.ssh = {
    githubUsers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = import ../../lib/github-users.nix;
      description = "GitHub accounts whose SSH pubkeys are authorized (github.com/<user>.keys).";
    };
  };

  config = {
    # OpenSSH rejects AuthorizedKeysCommand paths under group-writable /nix/store;
    # setting a numeric mode copies the script to a root-owned regular file in /etc/ssh.
    environment.etc."ssh/github-authorized-keys" = {
      source = githubKeys;
      mode = "0555";
    };

    services.openssh.enable = true;
    services.openssh.hostKeys = lib.mkIf haveHostSecret [
      {
        path = "/etc/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
    ];
    services.openssh.settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      AuthorizedKeysCommand = "/etc/ssh/github-authorized-keys %u";
      AuthorizedKeysCommandUser = "nobody";
    };

    # Static keys from the flake (GitHub snapshot + known user pubs). Live GitHub
    # fetch still runs at login for keys added since the last switch.
    users.users.potter.openssh.authorizedKeys.keys = loginKeys;
    users.users.potter.openssh.authorizedKeys.keyFiles = [ ../../secrets/ssh/flying/id_ed25519.pub ];
    users.users.root.openssh.authorizedKeys.keys = loginKeys;

    programs.ssh.knownHosts = {
      flying = {
        hostNames = [ "flying" "flying.taila8a640.ts.net" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKF++32ouEMmSRr9B9IviCajNJh7afjLT5nq5hGsvx38";
      };
      hammerpot = {
        hostNames = [ "hammerpot-server" "hammerpot-server.taila8a640.ts.net" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKwa5lsg9vmXxaKIbNiVEmuTL2qUaM7AYQTcHqzdeC9e";
      };
      crack = {
        hostNames = [ "crack" "crack.taila8a640.ts.net" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFNm4CVsS1YHKS2E6vnqb+C59tiI/E8VIYzEZZV6q9qg";
      };
    };

    systemd.tmpfiles.rules = [
      "d /home/potter/.ssh 0700 potter users -"
      "z /home/potter/.ssh/id_ed25519 0600 potter users -"
      "z /home/potter/.ssh/id_ed25519.pub 0644 potter users -"
    ] ++ lib.optional (haveHostSecret && builtins.pathExists hostUserPub)
      "C /home/potter/.ssh/id_ed25519.pub 0644 potter users - ${hostUserPub}";

    # Separate from login: agenix uses these local PRIVATE keys to decrypt .age files.
    # A recipient public key grants decryption access but is not a private-key backup.
    age.identityPaths = [
      "/etc/ssh/ssh_host_ed25519_key"
      "/home/potter/.ssh/id_ed25519"
    ];

    age.secrets = {
      user-ssh-key = lib.mkIf haveHostSecret {
        file = hostUserAge;
        owner = "potter";
        group = "users";
        mode = "0600";
        path = "/home/potter/.ssh/id_ed25519";
      };
      hammerpot-ssh = {
        file = ../../secrets/hammerpot-ssh.age;
        owner = "potter";
        group = "users";
        mode = "0600";
        path = "/home/potter/.ssh/ssh-key-2024-11-04.key";
      };
      crack-ssh = {
        file = ../../secrets/crack-ssh.age;
        owner = "potter";
        group = "users";
        mode = "0600";
        path = "/home/potter/.ssh/oracle.key";
      };
    };
  };
}
