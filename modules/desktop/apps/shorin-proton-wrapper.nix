# lossilk.desktop._.apps._.shorin-proton-wrapper —— 用 Proton 跑 exe 的包装器
# (bash CLI + 两个 GTK4 GUI)。
#
# 取代 apps._.bottles: Bottles 是整套沙箱式 prefix 管理器, 自带一份运行时栈, 而这里要的
# 只是「把这个 exe 跑起来」。上游的形态就是装上即用 —— 双击 exe 会静默初始化 ~/.proton,
# 之后直接运行, 不需要任何前置操作。
#
# 包是仓库本地 by-name 包 (pkgs/by-name/shorin-proton-wrapper): 上游只有脚本, 没有
# release 也没有 tag, 打包理由 (含许可证出处) 写在那个 derivation 开头。这里只做布线。
#
# ── 为什么这个切面有 nixos 半边, 而 bottles 没有 ──────────────────────────
# 「双击直接运行」要靠 .exe 的默认处理程序, 而默认处理程序是机器级事实:
# `xdg.mime.defaultApplications` 生成的是 /etc/xdg/mimeapps.list。所以那半边是 nixos
# class、走 host include, 不是用户会话的事。
#
# 不走 HM 的 `xdg.mimeApps`: 它写 ~/.config/mimeapps.list, 而那个文件是运行时状态,
# GTK 应用会自己重写, HM 接管后激活会以 "Existing file would be clobbered" 失败 ——
# 理由同 file-manager.nix 与 ai/magpie.nix 里记的那两条。系统级
# /etc/xdg/mimeapps.list 没有这个问题, 而且用户在 GUI 里改过之后,
# ~/.config/mimeapps.list 仍然优先。
#
# 2026-10-13 实测补充: 上面这套推断只对了一半。与本切面一起落地的机器级关联
# (xdg.mime.defaultApplications, 三条都在配置里, nix eval 验过) 在双击时**没有赢**:
# 双击 ~/Downloads/instyomi.exe 起来的是 protontricks-launch (protontricks 上游的
# protontricks-launch.desktop 同样声明了 application/x-ms-dos-executable 等 .exe 类型),
# 它弹出「选择 Steam 应用」问你要用哪个游戏的前缀。往 ~/.config/mimeapps.list 手工补上
# 同样三行之后才生效 (双击 LeiGodSetup.exe 正常进 wrapper)。glib / Nautilus 为什么忽略
# 机器级那份没有查明, 能确定的只有现象: 用户级那份说了算。所以 gaming.nix 里同时摘掉了
# protontricks 的 .exe 关联, 让这个位置只剩一个候选。那份用户级文件不归本切面管
# (理由见上), 也就是说: 它被 GNOME 重写掉之后, 双击 exe 会退回 protontricks —— 除非
# gaming.nix 那处保险已经在系统里。
#
# 两个半边留在同一个切面, 是为了让「关联」和「提供关联的那个包」一起走 —— 挪到
# system/xdg 那层的话, 没 include 本切面的 host 会留下一条指向不存在 .desktop 的关联。
#
# 三个 MIME 类型都写: 上游那两个 .desktop 自己就声明了这三个, 而 *.exe 究竟解析成哪一个
# 由 shared-mime-info 的权重决定, 三个都指过去则谁赢都一样。默认指向
# run-windows-program 那份 (`Exec=shorin-proton-wrapper %f`) —— 那正是上游的「双击直接
# 运行」; 另一份 configure (设置运行环境) 按上游设计留 NoDisplay, 从管理器或终端进。
{inputs, ...}: let
  exeHandler = "shorin-proton-wrapper-run-windows-program.desktop";
in {
  lossilk.desktop._.apps._.shorin-proton-wrapper = {
    # `inputs` 取在外层: den 的 class module 只注入 pkgs/lib 等, 不注入 inputs ——
    # 写进 class module 的函数签名会在求值时炸。消费本地包的既定形态是显式取
    # `inputs.self.packages.${system}.<name>` (同 aghub.nix / pulse.nix), 而不是
    # `pkgs.<name>`: 后者会把「这是本地包还是 nixpkgs 包」藏起来。
    homeManager = {pkgs, ...}: {
      home.packages = [
        inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.shorin-proton-wrapper
      ];
    };

    nixos = _: {
      xdg.mime.defaultApplications = {
        "application/x-ms-dos-executable" = exeHandler;
        "application/x-msdownload" = exeHandler;
        "application/vnd.microsoft.portable-executable" = exeHandler;
      };
    };
  };
}
