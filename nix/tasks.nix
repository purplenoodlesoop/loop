{ pkgs, inputs, ... }:
let
  kelp = "${inputs.kelp.packages.${pkgs.stdenv.hostPlatform.system}.kelp}/bin/kelp";
in
{
  tasks = {
    fmt = {
      description = "Format Kelp and Nix sources";
      body = ''
        set -euo pipefail
        cd "$(git rev-parse --show-toplevel)"
        ${kelp} fmt .
        ${pkgs.nixfmt}/bin/nixfmt flake.nix nix/*.nix nixos/*.nix
      '';
    };

    board-key = {
      description = "Give loop the agentboard key of its agent user (run on its machine)";
      body = ''
        set -euo pipefail
        read -rsp "paste the key agentboard showed for the loop agent: " key; echo
        [ -n "$key" ] || { echo "nothing pasted; nothing written."; exit 1; }
        owner=$(stat -c %U /var/lib/loop)
        sudo mkdir -p /etc/loop
        printf '%s' "$key" | sudo tee /etc/loop/board.key >/dev/null
        unset key
        sudo chown "''${owner}:root" /etc/loop/board.key
        sudo chmod 0400 /etc/loop/board.key
        echo "saved to /etc/loop/board.key."
      '';
    };
  };
}
