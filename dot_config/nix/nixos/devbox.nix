# Headless NixOS dev VM running on TrueNAS (KVM/virtio, UEFI).
# Everything a remote dev box needs: SSH, zsh, Nix tooling, podman, and the
# packages shared with the other machines (packages.nix), minus GUI apps.
{ pkgs, lib, modulesPath, ... }:
let
  username = "lchagnoleau";

  # GUI-only packages from packages.nix that are useless on a headless box.
  guiOnly = [ "drawio" ];
  sharedPackages = builtins.filter
    (p: !(builtins.elem (lib.getName p) guiOnly))
    (import ../packages.nix pkgs);
in
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ./disko-devbox.nix
  ];

  # --- Boot ---------------------------------------------------------------
  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # --- System -------------------------------------------------------------
  networking.hostName = "devbox";
  networking.useNetworkd = true;
  networking.useDHCP = true;
  networking.firewall.allowedTCPPorts = [ 22 ];

  time.timeZone = "Europe/Paris";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "us";

  services.qemuGuest.enable = true;
  services.fstrim.enable = true; # give freed blocks back to the ZFS zvol
  zramSwap.enable = true;

  # --- Nix ----------------------------------------------------------------
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    trusted-users = [ "root" username ];
    auto-optimise-store = true;
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  # Run prebuilt binaries (mise tools, VS Code / Zed remote servers, ...).
  programs.nix-ld.enable = true;

  # --- User ---------------------------------------------------------------
  programs.zsh.enable = true;
  users.users.${username} = {
    isNormalUser = true;
    shell = pkgs.zsh;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHLpwBIFmrOYpcxB0KbmfZlMjP3oEJ/dcrHf8UzI+RFV bw"
    ];
    packages = sharedPackages;
  };
  # Key-only SSH, so there is no password to type for sudo either.
  security.sudo.wheelNeedsPassword = false;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # --- Containers ---------------------------------------------------------
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    defaultNetwork.settings.dns_enabled = true;
  };

  environment.systemPackages = [
    pkgs.git
    pkgs.chezmoi
    pkgs.vim
    pkgs.gcc
  ];

  # Release the first install was made with; do not change afterwards.
  system.stateVersion = "26.11";
}
