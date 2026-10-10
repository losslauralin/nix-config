# lossilk.desktop._.social._.piliplus —— PiliPlus (B 站第三方客户端, Flutter GUI)。
#
# B 站与 qq/telegram/wechat 同属社交/内容平台, 所以挂在 social 子命名空间下,
# 不是 apps。
#
# 包本身是仓库本地 by-name 包 (pkgs/by-name/piliplus), 从上游 release 的 .deb 打包。
# 为什么没像 nixpkgs 那样源码构建: nixpkgs 的 Flutter 版本比上游需要的旧, 上游从
# 2.1.1 起依赖的 material_ui fork 引用了新 SDK 的内部符号, 编不过。完整理由和实测
# 记录写在那个 derivation 顶部的注释里 —— 这里不重复。
#
# 同 aghub.nix: `inputs` 取在外层, 因为 den 的 class module 只注入 pkgs/lib,
# 不注入 inputs; 消费本地包显式写 `inputs.self.packages.${system}.piliplus`,
# 而不是靠 `pkgs.piliplus`, 以免分不清这是本地包还是 nixpkgs 包。
#
# 只装包, 不碰配置文件: PiliPlus 的登录态 / 播放设置 / 缓存都是应用运行期自己写的
# 状态 (跟 obsidian 的 settings 同理), 不是 Nix 该生成的东西。
{inputs, ...}: {
  lossilk.desktop._.social._.piliplus.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.piliplus
    ];
  };
}
