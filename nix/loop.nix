{
  kelp,
  task,
  pkgs,
  inputs,
  ...
}:
{
  loop = kelp {
    src = ../.;
    main = "Loop";
    messages = "${inputs.desk}/proto";
    installed = "release";
    # Its release test is a build as long as all the others together.
    jobs.loop-engine = [ "release-Daemon.EngineTests" ];
  };

  board-key = task {
    about = "Give loop the agentboard key of its agent user (run on its machine)";
    on = "linux";
    tools = [ pkgs.coreutils ];
    run = ''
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
}
