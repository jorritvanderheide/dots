# Makes the image to flash onto babieca's userdata from its disk image
# (system.build.image): the same partitions, with the root inside LUKS2
# under a passphrase asked for here. Done here and not in the build, where
# the volume key would be in the Nix store and on the builder. No root
# needed: systemd-repart writes the image without loop devices.

if [[ $# -ne 2 ]]; then
	echo "Usage: babieca-encrypt <disk image's folder> <image to write>" >&2
	exit 1
fi
source=$1
target=$2

if [[ -e $target ]]; then
	echo "$target is there already." >&2
	exit 1
fi

# The partitions' copies next to the target, which they are as large as,
# and the passphrase in memory.
work=$(mktemp -d "$(dirname "$target")/babieca-encrypt.XXXXXX")
secret=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/babieca-encrypt.XXXXXX")
trap 'rm -rf "$work" "$secret"' EXIT

read -r -s -p "Passphrase for the phone's disk: " passphrase
echo
read -r -s -p "Again: " again
echo
if [[ -z $passphrase || $passphrase != "$again" ]]; then
	echo "Empty, or not the same twice." >&2
	exit 1
fi
printf '%s' "$passphrase" >"$secret/key"

# Where a partition starts and how long it is, from what the build wrote
# down, as "offset size".
extent() {
	jq -r --arg label "$1" '.[] | select(.label == $label) | "\(.offset) \(.raw_size)"' "$source/repart-output.json"
}

copy() {
	local offset size
	read -r offset size < <(extent "$1")
	dd if="$source/image.raw" of="$2" bs=1M iflag=skip_bytes,count_bytes \
		skip="$offset" count="$size" conv=sparse status=none
}

echo "Copying the partitions out..."
copy ESP "$work/esp.raw"
copy nixos "$work/root.raw"

mkdir "$work/repart.d"
cat >"$work/repart.d/00-padding.conf" <<DEFINITION
[Partition]
Type=linux-generic
Label=linux-generic
SizeMinBytes=15M
SizeMaxBytes=15M
DEFINITION
cat >"$work/repart.d/10-esp.conf" <<DEFINITION
[Partition]
Type=esp
Label=ESP
CopyBlocks=$work/esp.raw
DEFINITION
cat >"$work/repart.d/20-root.conf" <<DEFINITION
[Partition]
Type=root-arm64
Label=nixos
Encrypt=key-file
CopyBlocks=$work/root.raw
DEFINITION

echo "Encrypting the root..."
systemd-repart --offline=yes --empty=create --size=auto --sector-size=4096 \
	--definitions="$work/repart.d" --key-file="$secret/key" --dry-run=no "$target" >/dev/null

echo "Written: $target"
