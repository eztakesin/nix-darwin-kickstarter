{
  pkgs,
  my,
  ...
}: {
  # 声明式配置 ~/.ssh/config
  #
  # 2026-08-13 语法现代化 (对照 home-manager 钉定版的 modules/programs/ssh.nix):
  #   · `settings` 是现行写法 (matchBlocks 已标废弃并映射到它), 结构保留;
  #   · 键名改用 ssh_config 上游原生大小写 (User/IdentityFile/...) —— 模块文档
  #     要求 "upstream directive names"; 小写也能跑 (ssh 不分大小写) 但非规范;
  #   · enableDefaultConfig 旧缺省垫片"将来会废弃", 按模块给的等价片段显式写成
  #     settings."*", 不再吃隐式缺省。
  programs.ssh = {
    enable = true;
    # 强制安装 Nix 提供的原汁原味的完整版 OpenSSH（自带 FIDO2 支持）
    # 覆盖默认的 null（如果不写这行，macOS 默认会去调用自带的阉割版 /usr/bin/ssh，导致报错）
    package = pkgs.openssh;

    # 敏感的 HostName/IP 继续留在仓库外的 include 文件里; 主机别名本身 (User / IdentityFile /
    # 复用策略) 也不进公开仓库, 写在 git 忽略的 my/private.nix 的 `ssh.hosts` 里, 见下方合并。
    includes = ["~/.ssh/config.d/hosts"];

    enableDefaultConfig = false;

    settings =
      {
        # 显式写出原 enableDefaultConfig 的缺省 (模块注释给的等价片段)
        "*" = {
          ForwardAgent = false;
          AddKeysToAgent = "no";
          IdentitiesOnly = true;
          Compression = false;
          ServerAliveInterval = 0;
          ServerAliveCountMax = 3;
          # Aligned with nixos-config/home/modules/ssh.nix: prevents same-user
          # malware from harvesting server IPs/hostnames out of ~/.ssh/known_hosts.
          HashKnownHosts = true;
          UserKnownHostsFile = "~/.ssh/known_hosts";
          ControlMaster = "no";
          # Hashed control socket filename (%C) avoids leaking hostnames in ~/.ssh/.
          ControlPath = "~/.ssh/cm-%C";
          ControlPersist = "no";
        };

        "github.com" = {
          User = "git";
          IdentityFile = "~/.ssh/id_ed25519_sk";
          IdentitiesOnly = true;
          ServerAliveInterval = 4;
          ServerAliveCountMax = 30;
        };
      }
      # 机器私有的主机块 (my/private.nix → ssh.hosts), 与上面的通用块按名字合并。
      // ((my.ssh or {}).hosts or {});
  };
}
