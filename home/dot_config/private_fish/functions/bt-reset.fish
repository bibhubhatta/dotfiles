function bt-reset --description 'Re-probe the USB Bluetooth adapter and restart bluetoothd'
    # Unsticks a Bluetooth controller that stops reconnecting devices, without a reboot.
    # An rfkill/power toggle only re-powers the radio; this makes the kernel drop and
    # re-probe the USB device (like an unplug/replug) and gives bluetoothd a fresh start.
    if test (uname) != Linux
        echo "bt-reset: Linux only" >&2
        return 1
    end

    set -l hci hci0
    set -q argv[1]; and set hci $argv[1]
    if not test -e /sys/class/bluetooth/$hci/device
        echo "bt-reset: no Bluetooth adapter $hci" >&2
        return 1
    end

    # hciN/device is the adapter's USB interface; its parent is the USB device, whose
    # `authorized` flag detaches and re-attaches it.
    set -l usbdev (path dirname (path resolve /sys/class/bluetooth/$hci/device))
    if not test -f $usbdev/authorized; or not test -f $usbdev/idVendor
        echo "bt-reset: $hci is not a USB adapter ($usbdev)" >&2
        return 1
    end

    echo "Re-probing $hci ("(cat $usbdev/idVendor):(cat $usbdev/idProduct)") at $usbdev"
    echo 0 | sudo tee $usbdev/authorized >/dev/null; or return 1
    sleep 3
    echo 1 | sudo tee $usbdev/authorized >/dev/null; or return 1

    # The re-probed adapter may not get the same hciN index back, so wait on the device.
    set -l found
    for i in (seq 20)
        set found $usbdev/*/bluetooth/hci*
        set -q found[1]; and break
        sleep 1
    end
    if not set -q found[1]
        echo "bt-reset: adapter did not come back within 20s" >&2
        return 1
    end

    # bluetoothd is D-Bus activated and may already have respawned against the old
    # adapter state; restart it so it starts clean.
    sudo systemctl restart bluetooth; or return 1
    sleep 2
    echo "Adapter back as "(path basename $found[1])"; press a key on the keyboard to reconnect."
    bluetoothctl show | string match -r '^\s+Power(?:ed|State): .*'
end
