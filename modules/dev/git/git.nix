{
  lossilk.dev._.git = {
    homeManager = {
      programs = {
        gh = {
          enable = true;
          settings = {
            git_protocol = "ssh";
            prompt = "enabled";
            aliases = {
              co = "pr checkout";
              pv = "pr view";
            };
          };
        };

        lazygit.enable = true;

        difftastic.enable = true;
        git = {
          enable = true;
          lfs.enable = true;
          settings = {
            user = {
              name = "Loss";
              email = "lossilklauralin@gmail.com";
            };
            init.defaultBranch = "main";
            pull.rebase = true;
            rerere = {
              enabled = true;
              autoupdate = true;
            };
            core = {
              autocrlf = false;
              eol = "lf";
              excludesfile = "~/.global.gitignore";
            };
            column.ui = "auto";
            branch.sort = "-committerdate";
            tag.sort = "version:refname";
            diff = {
              renames = true;
              algorithm = "histogram";
              colorMoved = "plain";
              # 不开 mnemonicPrefix (= git 默认): 它会把 diff 头的路径前缀从 a/ b/
              # 改成按比较对象取名 (i/ 索引, w/ 工作区, c/ 提交), 而只认 a/ b/ 的
              # 工具就解析不出路径 —— Paseo 的「更改」面板因此只列文件名、内容空白
              # (packages/server/src/server/utils/diff-highlighter.ts 只剥 a/ b/ 这一对)。
            };
            push = {
              followTags = true;
              default = "simple";
              autoSetupRemote = true;
            };
            fetch = {
              prune = true;
              pruneTags = true;
            };
            rebase = {
              autoSquash = true;
              autoStash = true;
              updateRefs = true;
            };
            merge.conflictstyle = "zdiff3";
            interactive.singlekey = true;
            help.autocorrect = "prompt";
            alias = {
              br = "branch";
              co = "checkout";
              st = "status";
              ls = "log --pretty=format:\"%C(yellow)%h%Cred%d\\\\ %Creset%s%Cblue\\\\ [%cn]\" --decorate";
              ll = "log --pretty=format:\"%C(yellow)%h%Cred%d\\\\ %Creset%s%Cblue\\\\ [%cn]\" --decorate --numstat";
              cm = "commit -m";
              ca = "commit -am";
              dc = "diff --cached";
              amend = "commit --amend -m";
              unstage = "reset HEAD --";
              merged = "branch --merged";
              unmerged = "branch --no-merged";
            };
          };
        };
      };

      home.file.".global.gitignore".text = ''
        .DS_Store
        .env
        *.local.*
        .scratch
        *sync-conflict*
        .letta
      '';
    };
  };
}
