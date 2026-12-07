{ lib, modulesPath, ... }:

let
  loaderDir = modulesPath + "/system/boot/loader/systemd-boot";

  replaceOnce = from: to: source:
    assert lib.assertMsg (builtins.length (lib.splitString from source) == 2)
      "roundabout's systemd-boot customization needs updating for this nixpkgs revision";
    builtins.replaceStrings [ from ] [ to ] source;

  # Generate the final title before upstream hashes the entry for its filename.
  builder = builtins.toFile "roundabout-systemd-boot-builder.py" (
    lib.pipe (builtins.readFile (loaderDir + "/systemd-boot-builder.py")) [
      (replaceOnce "    if specialisation:\n        bootspec = bootspec.specialisations[specialisation]"
        (lib.concatStringsSep "\n" [
          "    is_eac = specialisation == \"eac\""
          "    generation_label = bootspec.label"
          "    generation_sort_key = bootspec.sortKey"
          "    entry_version = str(generation)"
          "    if is_eac:"
          "        entry_version += \".0\""
          "    elif specialisation is None and \"eac\" in bootspec.specialisations:"
          "        entry_version += \".1\""
          "    if specialisation:"
          "        bootspec = bootspec.specialisations[specialisation]"
        ]))
      (replaceOnce "system_dir(profile, generation, specialisation).stat()"
        "system_dir(profile, generation, None if is_eac else specialisation).stat()")
      (replaceOnce "name=DISTRO_NAME," ''name="EAC " + DISTRO_NAME if is_eac else DISTRO_NAME,'')
      (replaceOnce ''if specialisation else "",'' ''if specialisation and not is_eac else "",'')
      (replaceOnce "label=bootspec.label," "label=generation_label if is_eac else bootspec.label,")
      # systemd-boot sorts versions newest first within a sort key. Keep the
      # pair together and put normal first, independently of the entry filenames.
      (replaceOnce ''f"version {generation}"'' ''f"version {entry_version}"'')
      (replaceOnce ''f"sort-key {bootspec.sortKey}"''
        ''f"sort-key {generation_sort_key if is_eac else bootspec.sortKey}"'')

      # Use the owner's UEFI db key for the normal kernel's ESP copy when
      # sbctl has generated file-backed keys. Preserve CachyOS's EAC signature.
      (replaceOnce "def install_bootloader(args: argparse.Namespace) -> None:" ''
        def sign_normal_kernels(normal: set[Path], eac: set[Path]) -> None:
            keydir = Path("/var/lib/sbctl/keys/db")
            cert = keydir / "db.pem"
            key = keydir / "db.key"
            if not (cert.is_file() and key.is_file()):
                return

            for path in sorted(normal - eac):
                kernel = BOOT_MOUNT_POINT / path
                verify: list[str | Path] = ["@sbsigntool@/bin/sbverify", "--cert", cert]
                if subprocess.run([*verify, kernel], capture_output=True).returncode == 0:
                    continue
                with tempfile.TemporaryDirectory(dir=kernel.parent) as directory:
                    signed = Path(directory) / kernel.name
                    run(["@sbsigntool@/bin/sbsign", "--key", key, "--cert", cert,
                         "--output", signed, kernel])
                    run([*verify, signed])
                    with signed.open("rb") as image:
                        os.fsync(image.fileno())
                    signed.replace(kernel)


        def install_bootloader(args: argparse.Namespace) -> None:'')
      (replaceOnce "    default_entry_id: str | None = None"
        "    default_entry_id: str | None = None\n    normal_kernels: set[Path] = set()\n    eac_kernels: set[Path] = set()")
      (replaceOnce "        is_default = Path(bootspec.init).parent == default_config"
        (lib.concatStringsSep "\n" [
          "        normal_kernels.add(boot_path(bootspec.kernel))"
          "        # Even if invoked from the EAC child, default to its normal entry."
          "        eac = bootspec.specialisations.get(\"eac\")"
          "        is_default = Path(bootspec.init).parent == default_config or ("
          "            eac is not None and Path(eac.init).parent == default_config"
          "        )"
        ]))
      (replaceOnce "            is_default = Path(specialisation.init).parent == default_config"
        (lib.concatStringsSep "\n" [
          "            kernels = eac_kernels if specialisation_name == \"eac\" else normal_kernels"
          "            kernels.add(boot_path(specialisation.kernel))"
          "            is_default = specialisation_name != \"eac\" and Path(specialisation.init).parent == default_config"
        ]))
      (replaceOnce "    write_loader_conf(default_entry_id)"
        "    sign_normal_kernels(normal_kernels, eac_kernels)\n    write_loader_conf(default_entry_id)")
    ]
  );

  loaderModule = builtins.toFile "roundabout-systemd-boot.nix" (
    lib.pipe (builtins.readFile (loaderDir + "/systemd-boot.nix")) [
      (replaceOnce "\${./systemd-boot-builder.py}" ("\${" + builder + "}"))
      (replaceOnce "inherit (pkgs) python3;" "inherit (pkgs) python3 sbsigntool;")
    ]
  );
in
{
  disabledModules = [ "system/boot/loader/systemd-boot/systemd-boot.nix" ];
  imports = [ loaderModule ];

  environment.etc."roundabout-boot-mode".text = lib.mkDefault "normal\n";
}
