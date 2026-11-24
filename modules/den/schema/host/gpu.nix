# Host GPU metadata schema. Actual GPU values remain host specs; this file
# only owns the shared den.schema.host interface consumed by desktop/media Aspects.
{lib, ...}: let
  inherit (lib) mkOption types;
in {
  den.schema.host = {
    options.gpu.vaapi = mkOption {
      type = types.nullOr (
        types.enum [
          "nvidia"
          "intel"
          "amd"
        ]
      );
      default = null;
      description = "VA-API driver family on this host (null when not declared).";
    };
  };
}
