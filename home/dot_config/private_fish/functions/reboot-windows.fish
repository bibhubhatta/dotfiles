function reboot-windows --description 'Reboot into Windows once, then back to the normal boot order'
    # Sets the firmware's one-shot BootNext variable to the Windows Boot Manager entry and
    # reboots. BootNext is cleared after one use, so the boot after Windows follows BootOrder
    # again. The entry is looked up by name rather than number because Windows re-creates
    # it in whatever Boot#### slot is free.
    if not test -d /sys/firmware/efi
        echo "reboot-windows: this system did not boot in UEFI mode" >&2
        return 1
    end
    if not command -q efibootmgr
        echo "reboot-windows: efibootmgr is not installed" >&2
        return 1
    end

    # Only active entries (marked with *) are considered.
    set -l entries (efibootmgr | string match -rg '^Boot([0-9A-F]{4})\* Windows Boot Manager(?:\s|$)')
    switch (count $entries)
        case 0
            echo "reboot-windows: no active 'Windows Boot Manager' entry in efibootmgr" >&2
            return 1
        case 1
        case '*'
            echo "reboot-windows: several Windows Boot Manager entries ($entries); pick one with efibootmgr --bootnext" >&2
            return 1
    end

    sudo efibootmgr --bootnext $entries[1] >/dev/null; or return 1
    echo "Rebooting into Windows (Boot$entries[1]); the boot after that returns to the normal order."
    systemctl reboot
end
