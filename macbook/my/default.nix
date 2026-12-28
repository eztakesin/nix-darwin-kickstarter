# Recursive merge of redistributable defaults (`./public.nix`) and optional local overrides
# (`./private.nix`, git-ignored). Keeps arbitrary nested attribute overrides intact without pulling
# in the NixOS module system.
let
  base = import ./public.nix;
  overrides =
    if builtins.pathExists ./private.nix
    then import ./private.nix
    else {};

  merge = lhs: rhs:
    lhs
    // builtins.mapAttrs (
      name: value:
        if builtins.isAttrs value && builtins.isAttrs (lhs.${name} or null)
        then merge lhs.${name} value
        else value
    )
    rhs;
in
  merge base overrides
