builtins.listToAttrs (builtins.map (k: {
    name = k;
    value = true;
  }) [
    "enableBashIntegration"
    "enableFishIntegration"
    "enableZshIntegration"
  ])
