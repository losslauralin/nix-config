# 在此切面声明全局编辑器选择对应的 EDITOR 和 VISUAL 环境变量。
{
  lossilk.dev._.editors._.neovim.homeManager = {
    programs.neovim = {
      enable = true;
      withRuby = false;
      withPython3 = false;
    };
    home.sessionVariables = {
      EDITOR = "nvim";
      VISUAL = "nvim";
    };
  };
}
