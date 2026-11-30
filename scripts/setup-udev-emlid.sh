#!/bin/bash

# udev rule setup for the Emlid Reach M+ (Unitree Go1)
# This creates a persistent symlink so the device is always at /dev/emlid

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Check if script is run as root
if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}Please run this script as root or use sudo.${NC}"
  exit 1
fi

echo -e "${GREEN}=== Emlid udev Rule Setup ===${NC}"
echo ""

# Rule installed from this repo (verified on the Go1's Reach M+, 3032:0012)
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_RULE="${SCRIPT_DIR}/udev/98-emlid.rules"
UDEV_RULES_FILE="/etc/udev/rules.d/98-emlid.rules"
SYMLINK_NAME="emlid"

if [ ! -f "$SOURCE_RULE" ]; then
  echo -e "${RED}Rules file not found: ${SOURCE_RULE}${NC}"
  exit 1
fi

echo -e "${YELLOW}Installing udev rule...${NC}"
install -m 0644 "$SOURCE_RULE" "$UDEV_RULES_FILE"

echo -e "${GREEN}udev rule installed: $UDEV_RULES_FILE${NC}"
cat "$UDEV_RULES_FILE"

# Reload udev rules
echo ""
echo -e "${YELLOW}Reloading udev rules...${NC}"
udevadm control --reload-rules
udevadm trigger
udevadm settle

echo ""
echo -e "${GREEN}=== Setup Complete! ===${NC}"
echo ""
echo "Your Emlid will now be available at: /dev/$SYMLINK_NAME"
echo ""
echo -e "${YELLOW}Testing...${NC}"
if [ -e "/dev/$SYMLINK_NAME" ]; then
    echo -e "${GREEN}✓ Symlink /dev/$SYMLINK_NAME exists!${NC}"
    ls -l /dev/$SYMLINK_NAME
else
    echo -e "${YELLOW}Symlink not found yet. Please unplug and replug your device.${NC}"
fi
