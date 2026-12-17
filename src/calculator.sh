#!/bin/sh
# Calculator in a window of the web page. The window belongs to the open /dev/dom:
# it appears when the device is opened and goes when this program ends.

dev=${DOM_DEVICE:-/dev/dom}
dir=${CALCULATOR_DIR:-@datadir@}

# A window closed from the page must give Lua a write error, not kill it.
trap '' PIPE

if [ -e "$dev" ]; then
	# "<>" opens for reading and writing, ">&0" makes it the output too.
	# exec does not return, so what follows runs only if the open failed.
	{ exec lua "$dir/main.lua"; } <>"$dev" >&0
	echo "calculator: cannot open $dev. Is the web page with the IO-DOM running?" >&2
else
	echo "calculator: there is no $dev." >&2
	echo "The kernel needs CONFIG_DOMIO, and the machine must run in the web page." >&2
fi
exit 1
