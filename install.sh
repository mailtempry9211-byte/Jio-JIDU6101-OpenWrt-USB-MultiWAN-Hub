#!/bin/sh
# One-click installer for JioRouter AX6000 (JIDU6101) OpenWrt 6.12.93
# Installs verified 6.12.93 USB/VFAT/Serial/iPhone kernel modules,
# applies the Travelmate multi-radio netcheck patch, and configures p910nd + Samba4.
set -e

KVER="$(uname -r)"
ARCH="$(uname -m)"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"

echo "=== JIDU6101 OpenWrt 6.12.93 USB & Multi-WAN Setup ==="
echo "Detected kernel: ${KVER} (${ARCH})"

if [ "${KVER}" != "6.12.93" ] || [ "${ARCH}" != "aarch64" ]; then
    echo "ERROR: These modules are built strictly for kernel 6.12.93 (aarch64)."
    echo "Found: ${KVER} (${ARCH}). Aborting safely."
    exit 1
fi

MOD_DST="/lib/modules/6.12.93"
mkdir -p "${MOD_DST}" /etc/modules.d

echo "=== 1. Installing 11 verified 6.12.93 kernel modules ==="
for ko in usblp.ko fat.ko vfat.ko nls_cp437.ko nls_iso8859-1.ko \
          ipheth.ko usbserial.ko cdc-acm.ko ch341.ko cp210x.ko ftdi_sio.ko; do
    if [ ! -f "${SCRIPT_DIR}/kmods-6.12.93/${ko}" ]; then
        echo "ERROR: Missing ${SCRIPT_DIR}/kmods-6.12.93/${ko}"
        exit 1
    fi
    cp -f "${SCRIPT_DIR}/kmods-6.12.93/${ko}" "${MOD_DST}/${ko}"
    chmod 644 "${MOD_DST}/${ko}"
done

echo "=== 2. Loading modules in dependency order ==="
for mod in nls_cp437 nls_iso8859-1 fat vfat usblp usbserial ch341 cp210x ftdi_sio cdc-acm ipheth; do
    mod_norm="$(echo "${mod}" | tr '-' '_')"
    if lsmod | awk '{print $1}' | grep -qx "${mod_norm}"; then
        echo "Already loaded: ${mod}"
    else
        echo "Loading: ${MOD_DST}/${mod}.ko"
        insmod "${MOD_DST}/${mod}.ko"
    fi
done

echo "=== 3. Persisting boot module autoload (/etc/modules.d/) ==="
cat > /etc/modules.d/30-fs-vfat << 'EOF'
nls_cp437
nls_iso8859-1
fat
vfat
EOF

cat > /etc/modules.d/60-usb-printer << 'EOF'
usblp
EOF

cat > /etc/modules.d/65-usb-serial << 'EOF'
usbserial
cdc-acm
ch341
cp210x
ftdi_sio
EOF

cat > /etc/modules.d/66-usb-net-ipheth << 'EOF'
ipheth
EOF

echo "=== 4. Applying Travelmate multi-radio netcheck patch (if Travelmate installed) ==="
if [ -f /usr/lib/travelmate-functions.sh ] && [ -f "${SCRIPT_DIR}/patches/travelmate-functions.sh" ]; then
    [ -f /usr/lib/travelmate-functions.sh.orig ] || cp /usr/lib/travelmate-functions.sh /usr/lib/travelmate-functions.sh.orig
    cp -f "${SCRIPT_DIR}/patches/travelmate-functions.sh" /usr/lib/travelmate-functions.sh
    chmod 644 /usr/lib/travelmate-functions.sh
    echo "Updated /usr/lib/travelmate-functions.sh (backup at .orig)."
fi

echo "=== 5. Configuring USB Automount (fstab) ==="
if [ -f /etc/config/fstab ]; then
    uci set fstab.@global[0].anon_mount='1'
    uci set fstab.@global[0].auto_mount='1'
    uci commit fstab
    /etc/init.d/fstab enable
    /sbin/block mount 2>/dev/null || true
fi

echo "=== 6. Configuring USB Printer Server (p910nd on TCP 9100) ==="
if [ -x /etc/init.d/p910nd ]; then
    [ -f /etc/config/p910nd ] || touch /etc/config/p910nd
    uci -q get p910nd.@p910nd[0] >/dev/null || uci add p910nd p910nd >/dev/null
    uci set p910nd.@p910nd[0].device='/dev/usb/lp0'
    uci set p910nd.@p910nd[0].port='0'
    uci set p910nd.@p910nd[0].bidirectional='1'
    uci set p910nd.@p910nd[0].enabled='1'
    uci commit p910nd
    /etc/init.d/p910nd enable
    /etc/init.d/p910nd restart
fi

echo "=== 7. Configuring Samba4 USB Share (\\\\192.168.1.1\\USB) ==="
if [ -x /etc/init.d/samba4 ]; then
    while uci -q delete samba4.@sambashare[0]; do :; done
    uci set samba4.@samba[0].workgroup='WORKGROUP'
    uci set samba4.@samba[0].charset='UTF-8'
    uci set samba4.@samba[0].name='JioRouter'
    uci set samba4.@samba[0].description='JioRouter JIDU6101 USB Share'
    uci add samba4 sambashare >/dev/null
    uci set samba4.@sambashare[-1].name='USB'
    uci set samba4.@sambashare[-1].path='/mnt'
    uci set samba4.@sambashare[-1].read_only='no'
    uci set samba4.@sambashare[-1].guest_ok='yes'
    uci set samba4.@sambashare[-1].create_mask='0666'
    uci set samba4.@sambashare[-1].dir_mask='0777'
    uci set samba4.@sambashare[-1].force_root='1'
    uci commit samba4
    /etc/init.d/samba4 enable
    /etc/init.d/samba4 restart
fi

[ -x /etc/init.d/travelmate ] && /etc/init.d/travelmate restart || true

echo "=== Done! Active custom modules: ==="
lsmod | grep -E "^(usblp|vfat|fat|nls_cp437|nls_iso8859_1|ipheth|usbserial|cdc_acm|ch341|cp210x|ftdi_sio)\b" | sort
