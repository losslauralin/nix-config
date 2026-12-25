# lossilk.desktop._.apps._.logseq installs the Logseq 2.0 database edition (pkgs.logseq_2).
# nixpkgs still aliases pkgs.logseq to logseq-og (the maintenance-mode Markdown edition).
# Only user-session config is needed, so like apps._.prismlauncher and apps._.hmcl,
# this aspect declares only the homeManager class.
# Graph storage is runtime state selected in-app and is not managed by Nix.
{
  lossilk.desktop._.apps._.logseq = {
    homeManager = {pkgs, ...}: {
      home.packages = [
        pkgs.logseq_2
      ];
    };
  };
}
