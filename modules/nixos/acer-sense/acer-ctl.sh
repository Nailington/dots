#!/bin/sh
# Privileged helper for the DankMaterialShell acerSense plugin.
# Usage: acer-ctl {profile|fan|battery-limit|usb-charging|gpu|firmware-profile|firmware-fan} <value>
#        acer-ctl firmware-status
set -eu

PROFILE_SYS=/sys/firmware/acpi/platform_profile

# linuwu-sense exposes either nitro_sense (Nitro) or predator_sense (Predator).
NS=""
for d in /sys/devices/platform/acer-wmi/nitro_sense /sys/devices/platform/acer-wmi/predator_sense; do
    [ -d "$d" ] && NS="$d" && break
done

find_stock_controls() {
    [ -z "$NS" ] || return 1
    firmware_profile=""
    for d in /sys/devices/platform/acer-wmi/platform-profile/platform-profile-*; do
        [ -r "$d/profile" ] && [ -r "$d/choices" ] && firmware_profile="$d" && break
    done
    [ -n "$firmware_profile" ] || return 1
    for hwmon in /sys/devices/platform/acer-wmi/hwmon/hwmon*; do
        if [ -r "$hwmon/pwm1" ] && [ -r "$hwmon/pwm2" ] &&
           [ -r "$hwmon/pwm1_enable" ] && [ -r "$hwmon/pwm2_enable" ]; then
            return 0
        fi
    done
    return 1
}

need_ns() { [ -n "$NS" ] || { echo "linuwu-sense not found (no nitro_sense or predator_sense)" >&2; exit 1; }; }

write_stock_fan() {
    printf '%s\n' "$mode" > "$hwmon/pwm${1}_enable" || return 1
    if [ "$mode" = 1 ]; then
        printf '%s\n' "$duty" > "$hwmon/pwm$1"
    fi
}

set_stock_fans() {
    case "$1" in
        auto) mode=2 ;;
        max) mode=0 ;;
        quiet) mode=1; duty=102 ;;
    esac

    if write_stock_fan 1 && write_stock_fan 2; then
        return 0
    fi

    printf '2\n' > "$hwmon/pwm1_enable" || true
    printf '2\n' > "$hwmon/pwm2_enable" || true
    return 1
}

action="${1:-}"
value="${2:-}"

case "$action" in
    firmware-*)
        if ! find_stock_controls; then
            echo 'Stock Acer controls are unavailable.' >&2
            exit 1
        fi ;;
esac

case "$action" in
    firmware-status)
        fan=""
        case "$(cat "$hwmon/pwm1_enable"),$(cat "$hwmon/pwm2_enable")" in
            2,2) fan=auto ;;
            0,0) fan=max ;;
            1,1)
                if [ "$(cat "$hwmon/pwm1"),$(cat "$hwmon/pwm2")" = 102,102 ]; then
                    fan=quiet
                fi ;;
        esac
        printf '%s\n' "$(cat "$firmware_profile/profile")" "$(cat "$firmware_profile/choices")" "$fan" ;;
    firmware-profile)
        case "$value" in
            low-power|quiet|balanced|balanced-performance|performance)
                printf '%s\n' "$value" > "$firmware_profile/profile"
                [ "$(cat "$firmware_profile/profile")" = "$value" ] || {
                    echo "The firmware did not switch to $value." >&2
                    exit 1
                } ;;
            *) echo "firmware-profile: low-power|quiet|balanced|balanced-performance|performance" >&2; exit 1 ;;
        esac ;;
    firmware-fan)
        case "$value" in
            auto|quiet|max) set_stock_fans "$value" ;;
            *) echo "firmware-fan: auto|quiet|max" >&2; exit 1 ;;
        esac ;;
    profile)
        case "$value" in
            low-power|quiet|balanced|balanced-performance|performance)
                printf '%s' "$value" > "$PROFILE_SYS" ;;
            *) echo "profile: low-power|quiet|balanced|balanced-performance|performance" >&2; exit 1 ;;
        esac ;;
    fan)
        need_ns
        case "$value" in
            auto) value=0 ;;
            max) value=100 ;;
            quiet) value=40 ;;
            0|[1-9]|[1-9][0-9]|100) ;;
            *) echo "fan: auto|quiet|max|0-100" >&2; exit 1 ;;
        esac
        printf '%s' "$value,$value" > "$NS/fan_speed" ;;
    battery-limit)
        need_ns
        case "$value" in
            on)  printf '%s' "1" > "$NS/battery_limiter" ;;
            off) printf '%s' "0" > "$NS/battery_limiter" ;;
            *) echo "battery-limit: on|off" >&2; exit 1 ;;
        esac ;;
    usb-charging)
        need_ns
        case "$value" in
            off)      printf '%s' "0"      > "$NS/usb_charging" ;;
            10|20|30) printf '%s' "$value" > "$NS/usb_charging" ;;
            *) echo "usb-charging: off|10|20|30" >&2; exit 1 ;;
        esac ;;
    gpu)
        case "$value" in
            hybrid|integrated|nvidia)
                command -v envycontrol >/dev/null 2>&1 || { echo "envycontrol not found" >&2; exit 1; }
                envycontrol -s "$value" ;;
            *) echo "gpu: hybrid|integrated|nvidia" >&2; exit 1 ;;
        esac ;;
    *)
        echo "usage: acer-ctl {profile|fan|battery-limit|usb-charging|gpu|firmware-profile|firmware-fan} <value>" >&2
        echo "       acer-ctl firmware-status" >&2
        exit 1 ;;
esac
