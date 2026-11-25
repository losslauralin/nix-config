# 此切面配置 fcitx5、Rime 和万象拼音 PRO，采用小鹤双拼与墨奇辅码词库。
# `直接辅助` 只决定辅码紧跟在双拼后直接输入。辅码类型由本地包中的
# Arch Linux CN `*-moqi-fuzhu` 数据和词库决定。
{inputs, ...}: {
  lossilk.desktop._.input._.fcitx5-rime-wanxiang = {
    nixos = {pkgs, ...}: let
      rime-wanxiang = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.rime-wanxiang;
      rime-wanxiang-gram = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.rime-wanxiang-gram;
    in {
      i18n.inputMethod = {
        enable = true;
        type = "fcitx5";
        fcitx5 = {
          # 在 Wayland 下启用原生 text-input 前端，不再全局导出 GTK_IM_MODULE/QT_IM_MODULE=fcitx，
          # 避免 GTK4 等原生 Wayland 应用走旧 D-Bus IM module 时与客户端 key-pressed 冲突。
          waylandFrontend = true;
          addons = [
            (pkgs.fcitx5-rime.override {
              rimeDataPkgs = [rime-wanxiang rime-wanxiang-gram];
            })
          ];
        };
      };

      environment.systemPackages = [pkgs.kdePackages.fcitx5-configtool];

      # NixOS 的 nixos/modules/i18n/input-method/fcitx5.nix 模块只将 Qt6 插件目录写入 QT_PLUGIN_PATH。
      # 因此 Qt5 程序找不到 fcitx5-qt5 的 platforminputcontext 插件。
      # 该问题在腾讯会议这类自带 Qt5 的闭源程序上表现明显。
      # 它的 wrapper 会将自带插件目录前置到 QT_PLUGIN_PATH，只能依靠继承的环境值补齐输入法插件。
      # 列表类型的 environment.variables 在模块系统中按拼接合并，因此这里追加的路径不会覆盖模块写入的 Qt6 目录。
      environment.variables.QT_PLUGIN_PATH = [
        "${pkgs.libsForQt5.fcitx5-qt}/${pkgs.libsForQt5.qtbase.qtPluginPrefix}"
      ];
    };

    homeManager = {
      pkgs,
      lib,
      ...
    }: {
      # rime 的 schema 编译缓存不在 Nix 管理范围内，且 librime 只根据 mtime 判断是否需要重新部署。
      # nix store 中文件的 mtime 恒为 0，因此数据包版本变化时，rime 不会自动重建 $HOME/.local/share/fcitx5/rime/build/。
      # 此激活脚本用 stamp 文件记录数据包的 store path，在路径变化时清理缓存以触发 rime 重新部署。
      # 大模型语法包 rime-wanxiang-gram 不纳入该 stamp。
      # 它是运行时从数据目录直接读取的 .gram blob，不参与部署编译。
      # build/ 目录中只包含从 yaml 和词库编译生成的 *.table.bin 与 *.prism.bin 文件。
      # 更换 gram 包后，fcitx5 重启即可从新的 store path 读取新内容，清理 build/ 只会重复编译全部 schema。
      home.activation.rimeWanxiangDataChanged = lib.hm.dag.entryAfter ["writeBoundary"] ''
        rimeDir="$HOME/.local/share/fcitx5/rime"
        stamp="$rimeDir/.wanxiang-data"
        dataPath="${inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.rime-wanxiang}"
        if [ "$(cat "$stamp" 2>/dev/null)" != "$dataPath" ]; then
          run --silence rm -rf "$rimeDir/build"
          run mkdir -p "$rimeDir"
          run --quiet sh -c 'printf "%s\n" "$1" > "$2"' _ "$dataPath" "$stamp"
        fi
      '';

      # 触发键保留 fcitx5 内建的 `Control+space`、Zenkaku_Hankaku 和 Hangul，并清空使用 Super 的两个全局快捷键。
      # fcitx5 内建默认包含以下两项，未显式清空时会生效：
      #   - EnumerateGroupForwardKeys = Super+space，切换到下一输入法组
      #   - EnumerateGroupBackwardKeys = Super+Shift+space
      # Umbriel 内建键位将 Mod+Space 绑定为 launcher 或概览类动作。
      # 两个功能同时监听同一个组合键时，按下 Mod+Space 会同时切换输入法组并触发 compositor 动作。
      #
      # 将值设为空字符串会清空该列表。fcitx5 的列表型选项以无值的 `Key=` 表示空列表，见上游 globalconfig.cpp 和 fcitx5 自动生成的 config。
      # 此处不写 TriggerKeys。fcitx5 以 `partial` 模式加载该文件，未指定的键会回退到内建默认，因此 Control+space 仍是 rime 的触发键。
      #
      # 不要改用 Home Manager 的 `i18n.inputMethod.fcitx5.settings.globalOptions`。
      # 该选项会在 `~/.config/fcitx5` 放置覆盖整个目录的 linkFarm。
      # 但 fcitx5 运行时需要在该真实目录中写入 profile、conf/notifications.conf 和 cached_layouts。
      # 激活时会因 `Existing file '/home/loss/.config/fcitx5' would be clobbered` 而失败。
      # 本切面按单文件管理 classicui.conf 和 rime/* 等 fcitx5 配置，此处保持同一方式。
      xdg.configFile."fcitx5/config".text = ''
        [Hotkey]
        EnumerateGroupForwardKeys=
        EnumerateGroupBackwardKeys=
      '';

      xdg.configFile."fcitx5/conf/classicui.conf".text = ''
        Vertical Candidate List=False
        WheelForPaging=True
        Font=Noto Sans CJK SC 16
        Theme=macos-light-blur
        DarkTheme=macos-dark-blur
        UseDarkTheme=True
        UseAccentColor=False
        EnableFractionalScale=True
      '';

      xdg.dataFile = {
        "fcitx5/rime/default.custom.yaml".text = ''
          patch:
            schema_list:
              - schema: wanxiang_pro
        '';

        "fcitx5/rime/wanxiang_pro.custom.yaml".text = ''
          patch:
            speller/algebra:
              __patch:
                - wanxiang_algebra:/pro/小鹤双拼
                - wanxiang_algebra:/pro/直接辅助
            menu/page_size: 6
            menu/alternative_select_labels: ["1.", "2.", "3.", "4.", "5.", "6."]

            # 此处固定下列开关的状态，避免每次部署或重启后恢复默认。
            # 该写法按下标修改方案文件 switches 列表中对应项的 reset 值。
            # 下标依赖列表位置，升级 rime-wanxiang 后如果开关增减就会移位。
            # 升级后需按数据包中的 wanxiang_pro.schema.yaml 重新核对 switches 顺序。
            # 已按 18.1.2 核对，下标 3、5、10 和 12 均未移位。下标 8 从 prediction 换成了 context_reorder，不影响这些下标。
            # 各下标对应开关如下：
            #   - 3 为 emoji，开启表情
            #   - 5 为 chaifen_switch，开启拆分
            #   - 10 为注释组 [comment_off, fuzhu_hint, tone_hint]，设为 1 表示开启辅助码提示。辅助码提示与读音提示在同一组，只能开启其一
            #   - 12 为 abbrev，开启简码。上游默认已将 reset 设为 1，显式写出可防止随上游默认漂移
            switches/@3/reset: 1
            switches/@5/reset: 1
            switches/@10/reset: 1
            switches/@12/reset: 1
        '';

        "fcitx5/themes/macos-light-blur/theme.conf".text = ''
          [Metadata]
          Name=macOS Light Blur
          Version=1
          Author=lossilk
          Description=macOS-inspired translucent light theme

          [InputPanel]
          NormalColor=#000000
          HighlightColor=#ffffff
          HighlightBackgroundColor=#007aff
          HighlightCandidateColor=#ffffff
          EnableBlur=True
          BlurMask=blur-mask.svg
          FullWidthHighlight=False

          [InputPanel/ContentMargin]
          Left=7
          Right=7
          Top=7
          Bottom=7

          [InputPanel/TextMargin]
          Left=9
          Right=9
          Top=6
          Bottom=6

          [InputPanel/Background]
          Image=background.svg
          Color=#ffffffb0

          [InputPanel/Background/Margin]
          Left=16
          Right=16
          Top=16
          Bottom=16

          [InputPanel/Highlight]
          Image=highlight.svg
          # 仅在图片无法渲染时使用该颜色。在微信等部分窗口中 SVG 不生效。
          # 若缺少此回退颜色，高亮块只剩 HighlightCandidateColor 的白色文字，会变成看不见的白底。
          Color=#007aff

          [InputPanel/Highlight/Margin]
          Left=9
          Right=9
          Top=9
          Bottom=9

          [InputPanel/ShadowMargin]
          Left=6
          Right=6
          Top=6
          Bottom=6

          [Menu]
          NormalColor=#000000
          HighlightCandidateColor=#ffffff

          [Menu/Background]
          Image=background.svg

          [Menu/Background/Margin]
          Left=16
          Right=16
          Top=16
          Bottom=16

          [Menu/Highlight]
          Image=highlight.svg

          [Menu/Highlight/Margin]
          Left=9
          Right=9
          Top=9
          Bottom=9

          [Menu/ContentMargin]
          Left=7
          Right=7
          Top=7
          Bottom=7

          [Menu/TextMargin]
          Left=9
          Right=9
          Top=6
          Bottom=6
        '';

        "fcitx5/themes/macos-light-blur/background.svg".text = ''
          <svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
            <defs>
              <filter id="shadow" x="-50%" y="-50%" width="200%" height="200%">
                <feGaussianBlur stdDeviation="2"/>
              </filter>
            </defs>
            <rect x="6" y="8" width="36" height="34" rx="10" fill="#000000" fill-opacity="0.22" filter="url(#shadow)"/>
            <rect x="6" y="6" width="36" height="36" rx="10" fill="#ffffff" fill-opacity="0.69" stroke="#ffffff" stroke-opacity="0.72"/>
          </svg>
        '';

        "fcitx5/themes/macos-light-blur/highlight.svg".text = ''
          <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32">
            <rect x="1" y="1" width="30" height="30" rx="9" fill="#007aff"/>
          </svg>
        '';

        "fcitx5/themes/macos-light-blur/blur-mask.svg".text = ''
          <svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
            <rect x="6" y="6" width="36" height="36" rx="10" fill="#ffffff"/>
          </svg>
        '';

        "fcitx5/themes/macos-dark-blur/theme.conf".text = ''
          [Metadata]
          Name=macOS Dark Blur
          Version=1
          Author=lossilk
          Description=macOS-inspired translucent dark theme

          [InputPanel]
          NormalColor=#ffffffe6
          HighlightColor=#ffffff
          HighlightBackgroundColor=#007aff
          HighlightCandidateColor=#ffffff
          EnableBlur=True
          BlurMask=blur-mask.svg
          FullWidthHighlight=False

          [InputPanel/ContentMargin]
          Left=7
          Right=7
          Top=7
          Bottom=7

          [InputPanel/TextMargin]
          Left=9
          Right=9
          Top=6
          Bottom=6

          [InputPanel/Background]
          Image=background.svg
          Color=#00000066

          [InputPanel/Background/Margin]
          Left=16
          Right=16
          Top=16
          Bottom=16

          [InputPanel/Highlight]
          Image=highlight.svg
          # 仅在图片无法渲染时使用该颜色。在微信等部分窗口中 SVG 不生效。
          # 若缺少此回退颜色，高亮块只剩 HighlightCandidateColor 的白色文字，会变成看不见的白底。
          Color=#007aff

          [InputPanel/Highlight/Margin]
          Left=9
          Right=9
          Top=9
          Bottom=9

          [InputPanel/ShadowMargin]
          Left=6
          Right=6
          Top=6
          Bottom=6

          [Menu]
          NormalColor=#ffffffe6
          HighlightCandidateColor=#ffffff

          [Menu/Background]
          Image=background.svg

          [Menu/Background/Margin]
          Left=16
          Right=16
          Top=16
          Bottom=16

          [Menu/Highlight]
          Image=highlight.svg

          [Menu/Highlight/Margin]
          Left=9
          Right=9
          Top=9
          Bottom=9

          [Menu/ContentMargin]
          Left=7
          Right=7
          Top=7
          Bottom=7

          [Menu/TextMargin]
          Left=9
          Right=9
          Top=6
          Bottom=6
        '';

        "fcitx5/themes/macos-dark-blur/background.svg".text = ''
          <svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
            <defs>
              <filter id="shadow" x="-50%" y="-50%" width="200%" height="200%">
                <feGaussianBlur stdDeviation="2"/>
              </filter>
            </defs>
            <rect x="6" y="8" width="36" height="34" rx="10" fill="#000000" fill-opacity="0.42" filter="url(#shadow)"/>
            <rect x="6" y="6" width="36" height="36" rx="10" fill="#000000" fill-opacity="0.15" stroke="#ffffff" stroke-opacity="0.18"/>
          </svg>
        '';

        "fcitx5/themes/macos-dark-blur/highlight.svg".text = ''
          <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32">
            <rect x="1" y="1" width="30" height="30" rx="9" fill="#007aff"/>
          </svg>
        '';

        "fcitx5/themes/macos-dark-blur/blur-mask.svg".text = ''
          <svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
            <rect x="6" y="6" width="36" height="36" rx="10" fill="#ffffff"/>
          </svg>
        '';
      };
    };
  };
}
