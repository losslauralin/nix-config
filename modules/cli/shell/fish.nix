{
  den,
  lossilk,
  ...
}: {
  lossilk.cli._.shell._.fish = {
    includes = [
      lossilk.cli._.shell
      (den.provides.user-shell "fish")
    ];

    homeManager = {pkgs, ...}: {
      home.packages = with pkgs.fishPlugins; [
        colored-man-pages
        done
        foreign-env
        pkgs.libnotify
      ];

      programs.fish = {
        enable = true;

        shellAliases = {
          ".." = "cd ..";
          "..." = "cd ../..";
          grep = "grep --color=auto";
        };

        functions = {
          up = ''
            set -l count $argv[1]
            if test -z "$count"
              set count 1
            end
            set -l dir ""
            for i in (seq $count)
              set dir "../$dir"
            end
            cd $dir
          '';
          mkcd = ''
            mkdir -p $argv[1]
            and cd $argv[1]
          '';
        };

        interactiveShellInit = ''
          set fish_greeting
        '';
      };
    };
  };
}
