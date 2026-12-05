
uild is still running, and I'll tell you when it's done.


{
  description = "Prebuilt Jovian-NixOS packages for zero-two-deck, pushed to Cachix";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    jovian-nixos = {
      url = "github:Jovian-Experiments/Jovian-NixOS/development";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, jovian-nixos, ... }:
    let
      system = "x86_64-linux";
      inherit (nixpkgs) lib;

      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true; # steam, firmware blobs
        overlays = [ jovian-nixos.overlays.default ];
      };

      names = [
        "cecd"
        "dmemcg-booster"
        "galileo-mura"
        "gamescope"
        "gamescope-session"
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true; # steam, firmware blobs
        overlays = [ jovian-nixos.overlays.default ];
      };

      names = [
        "cecd"
        "dmemcg-booster"
        "galileo-mura"
        "gamescope"
        "gamescope-session"
        "gamescope-wsi"
        "holo-polkit-helpers"
        "holo-session-selection"
        "inputattach-cec-units"
        "inputplumber"
        "jovian-steam-protocol-handler"
        "jovian-stubs"
        "jovian-updater-logo-helper"
        "jupiter-dock-updater-bin"
        "jupiter-fan-control"
        "jupiter-hw-support"
        "linux-firmware-holo"
        "mangohud"
        "mesa-radeonsi"
        "mesa-radv"
        "noisetorch-ladspa"
        "pipewire"
        "powerbuttond"
        "scx-scheds"
        "steam"
        "steam-run"
        "steam-unwrapped"
        "steam_notif_daemon"
        "steamdeck-bios-fwupd"
        "steamdeck-dsp"
        "steamdeck-firmware"
        "steamdeck-hw-theme"
        "steamos-manager"
        "vpower"
        "wireplumber"
        "xdg-desktop-portal-gamescope"
        "xdg-desktop-portal-holo"
      ];

      # NEW: 32-bit builds. Steam turns on hardware.graphics.enable32Bit, so the
      # Deck also needs pkgsi686Linux's Jovian Mesa. Without these in the
      # cache, every flake update compiles Mesa twice on the Deck.
      # Exposed as <name>-i686, e.g. `nix build .#mesa-radv-i686`.
      names32 = [
        "mesa-radeonsi"
        "mesa-radv"
      ];

      jovian = lib.genAttrs names (n: pkgs.jovianPackages.${n});

      # NEW
      jovian32 = lib.listToAttrs (
        map (n: lib.nameValuePair "${n}-i686" pkgs.pkgsi686Linux.jovianPackages.${n}) names32
      );

      # NEW: everything that gets built and pushed
      all = jovian // jovian32;
    in
    {
      packages.${system} = all // {
        # `nix build` builds every package above in one go.
        default = pkgs.linkFarm "jovian-packages" (
          lib.mapAttrsToList (name: path: { inherit name path; }) all
        );
      };

      formatter.${system} = pkgs.nixpkgs-fmt;
    };
}

  https://github.com/pydevp/jovian-cache/blob/main/flake.nix

  Ran 4 shell commands · 1 failed

Same nixpkgs (c5553051), but different Jovian revisions. Checking which is newer and what Mesa attrs Jovian actually uses:

  Ran 1 shell command

The cache repo is 4 commits ahead of your Jovian, and one of those commits touches pkgs/mesa-radv. Checking whether that fully explains both misses:

  Ran 1 shell command

Interesting: the plain mesa-radeonsi hash matches the cache exactly, but the system is building a different hash (y2skxv5…). Something in the system modifies Mesa:

  Ran 3 shell commands

The two Mesa builds you're waiting on are the 32-bit (i686) versions, and the jovian-cache flake only builds 64-bit packages.

hardware.graphics.enable32Bit (which Steam needs) pulls in pkgsi686Linux.jovianPackages.mesa-radv and mesa-radeonsi. Those are exactly the two being compiled:

┌──────────────────────────────────────────┬────────────────────┬─────────────────────┐
│                 Package                  │ 64-bit (in cache?) │ 32-bit (in cache?)  │
├──────────────────────────────────────────┼────────────────────┼─────────────────────┤
│ mesa-radv (mesa-26.2.0.steamos-26.05.22) │ y1a5… ✅           │ yplnss… ❌ building │
├──────────────────────────────────────────┼────────────────────┼─────────────────────┤
│ mesa-radeonsi-jupiter                    │ 9jsr… ✅           │ y2skxv… ❌ building │
└──────────────────────────────────────────┴────────────────────┴─────────────────────┘

The cache flake uses pkgs.jovianPackages.${n} with system = "x86_64-linux", so it never builds the 32-bit Mesa. The Steam FHS environments and graphics-drivers-32bit depend on the 32-bit Mesa, so they rebuild too, but those steps are cheap.

Two other things I checked:
- nixpkgs matches (c5553051 in both).
- The cache's Jovian is 4 commits ahead of yours (558ff86a vs your 1b668dd7), and one of those commits bumps radv to 26.05.23. It doesn't cause a miss today because the cache still holds the build for your revision from an earlier run. It will once old paths get dropped, so it's worth keeping both locks updated together.

Fix in pydevp/jovian-cache/flake.nix: add the 32-bit Mesa to the outputs:

      jovian = lib.genAttrs names (n: pkgs.jovianPackages.${n});

      # Steam needs 32-bit GL/Vulkan (hardware.graphics.enable32Bit), so the
      # Deck also builds the i686 Mesa. Without these it compiles Mesa twice.
      jovian32 = lib.mapAttrs' (n: _: lib.nameValuePair "${n}-i686" pkgs.pkgsi686Linux.jovianPackages.${n}) (
        lib.genAttrs [ "mesa-radv" "mesa-radeonsi" ] (_: null)
      );
    in
    {
      packages.${system} = jovian // jovian32 // {
        default = pkgs.linkFarm "jovian-packages" (
          lib.mapAttrsToList (name: path: { inherit name path; }) (jovian // jovian32)
        );
      };

The CI runner should handle the i686 builds without changes, since x86_64 Linux builders can build i686 natively. I haven't changed that repo; I don't have it checked out and it's outside this project. Want me to clone it and open a PR with this?

Your local build is still running and will compile the two 32-bit Mesa builds this time.

Sautéed for 2m 5s · done 5:35 PM

Background command "Build system toplevel using sdeckcache" completed (exit code 0)

  Read 1 file

The build finished without errors, with both 32-bit Mesa builds compiled locally:

/nix/store/7sc19ks2dvxirvx8f0niysv4fkgz2nqi-nixos-system-zero-two-deck-27.05.20261201.c555305

That includes all four boot modes (base, desktop, kiosk and server, the last with the new 0.166.0 otel collector). I only built it; nothing was switched. To switch, either run sudo nixos-rebuild switch --flake . or commit and merge so the Deck deploys it. Since everything is already built locally, either way only takes a minute or two.

Still open: the jovian-cache PR to add the 32-bit Mesa builds. Want me to do that?

Cogitated for 6s · done 5:36 PM

❯ show me the full flake for the fix on the cache

Here's the full flake.nix for pydevp/jovian-cache. It's the original with the 32-bit Mesa builds added; the changes are marked # NEW:

{
  description = "Prebuilt Jovian-NixOS packages for zero-two-deck, pushed to Cachix";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    jovian-nixos = {
      url = "github:Jovian-Experiments/Jovian-NixOS/development";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, jovian-nixos, ... }:
    let
      system = "x86_64-linux";
      inherit (nixpkgs) lib;

      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true; # steam, firmware blobs
        overlays = [ jovian-nixos.overlays.default ];
      };

      names = [
        "cecd"
        "dmemcg-booster"
        "galileo-mura"
        "gamescope"
        "gamescope-session"
        "gamescope-wsi"
        "holo-polkit-helpers"
        "holo-session-selection"
        "inputattach-cec-units"
        "inputplumber"
        "jovian-steam-protocol-handler"
        "jovian-stubs"
        "jovian-updater-logo-helper"
        "jupiter-dock-updater-bin"
        "jupiter-fan-control"
        "jupiter-hw-support"
        "linux-firmware-holo"
        "mangohud"
        "mesa-radeonsi"
        "mesa-radv"
        "noisetorch-ladspa"
        "pipewire"
        "powerbuttond"
        "scx-scheds"
        "steam"
        "steam-run"
        "steam-unwrapped"
        "steam_notif_daemon"
        "steamdeck-bios-fwupd"
        "steamdeck-dsp"
        "steamdeck-firmware"
        "steamdeck-hw-theme"
        "steamos-manager"
        "vpower"
        "wireplumber"
        "xdg-desktop-portal-gamescope"
        "xdg-desktop-portal-holo"
      ];

      # NEW: 32-bit builds. Steam turns on hardware.graphics.enable32Bit, so the
      # Deck also needs pkgsi686Linux's Jovian Mesa. Without these in the
      # cache, every flake update compiles Mesa twice on the Deck.
      # Exposed as <name>-i686, e.g. `nix build .#mesa-radv-i686`.
      names32 = [
        "mesa-radeonsi"
        "mesa-radv"
      ];

      jovian = lib.genAttrs names (n: pkgs.jovianPackages.${n});

      # NEW
      jovian32 = lib.listToAttrs (
        map (n: lib.nameValuePair "${n}-i686" pkgs.pkgsi686Linux.jovianPackages.${n}) names32
      );

      # NEW: everything that gets built and pushed
      all = jovian // jovian32;
    in
    {
      packages.${system} = all // {
        # `nix build` builds every package above in one go.
        default = pkgs.linkFarm "jovian-packages" (
          lib.mapAttrsToList (name: path: { inherit name path; }) all
        );
      };

      formatter.${system} = pkgs.nixpkgs-fmt;
    };
}
