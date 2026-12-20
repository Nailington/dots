# Jobs source /etc/profile so the agent harness CLIs are on PATH
# (cron's default PATH is only system-path bin/sbin, not HM/user profiles).
{ pkgs, ... }:

let
  # Skip a tick if the previous job is still writing the shared workspace.
  runAutoRob = "potter . /etc/profile; ${pkgs.util-linux}/bin/flock -n -o \"$HOME/.config/auto-rob/cron.lock\" ${pkgs.auto-rob}/bin/auto-rob >> /var/log/auto-rob.log 2>&1";
in
{
  services.cron = {
    enable = true;
    systemCronJobs = [
      "TZ=America/New_York"
      # "53 9 * * * potter . /etc/profile; echo \"$PATH\" > /home/potter/test.txt"
      # Leave time before Robinhood's 19:30 ET cutoff for eligible fractional orders.
      "0 7,9,11,12,14,16,18,19 * * 1-5 ${runAutoRob}"
      "30 9,16 * * 1-5 ${runAutoRob}"
    ];
  };

  systemd.tmpfiles.rules = [
    "f /var/log/auto-rob.log 0644 potter users -"
  ];
}
