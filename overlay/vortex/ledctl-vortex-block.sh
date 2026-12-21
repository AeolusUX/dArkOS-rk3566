# ============ QRD Vortex F5: stick LEDs on two plain GPIOs ============
# gpio18 (GPIO0_C2) = white, gpio134 (GPIO4_A6) = orange, both = pink.
# The ES menu still offers the MCU colors, so they map onto the three the
# Vortex F5 has: red/yellow -> orange, blue/magenta -> pink, the rest -> white.
if grep -qa "Vortex" /proc/device-tree/model 2>/dev/null; then
	CFG=/home/ark/.config/led.cfg
	ENABLED=0; MODE=3; BRI=5; LEDCOUNT=12
	# shellcheck source=/dev/null
	[ -f "$CFG" ] && . "$CFG"
	gp() {
		[ -d /sys/class/gpio/gpio$1 ] || echo "$1" > /sys/class/gpio/export 2>/dev/null
		echo out > /sys/class/gpio/gpio$1/direction 2>/dev/null
		echo "$2" > /sys/class/gpio/gpio$1/value 2>/dev/null
	}
	BPID=/run/vortex-led-breathe.pid
	stop_breathe() {
		[ -f "$BPID" ] && kill "$(cat "$BPID")" 2>/dev/null
		rm -f "$BPID"
		pkill -f "^python3 /usr/local/bin/vortex-led-breathe" 2>/dev/null
		return 0
	}
	set_rgb() { stop_breathe; gp 18 "$1"; gp 134 "$2"; }
	breathe() {  # breathe <pins...>: fade in and out (software PWM)
		set_rgb 0 0
		setsid /usr/local/bin/vortex-led-breathe "$@" </dev/null >/dev/null 2>&1 &
		echo $! > "$BPID"
	}
	light_on() {
		case "$MODE" in
			3|5)       set_rgb 0 1 ;;        # red, yellow -> orange
			2|6)       set_rgb 1 1 ;;        # blue, magenta -> pink
			9)         set_rgb 0 0 ;;        # off
			19|21)     breathe 134 ;;        # breathing red, red-green -> breathing orange
			18|22)     breathe 18 134 ;;     # breathing blue, blue-red -> breathing pink
			1[0-9]|2[0-9]) breathe 18 ;;     # other breathing modes -> breathing white
			*)         set_rgb 1 0 ;;        # green, cyan, rainbow -> white
		esac
	}
	save() {
		mkdir -p "$(dirname "$CFG")"
		printf 'ENABLED=%s\nMODE=%s\nBRI=%s\nLEDCOUNT=%s\n' "$ENABLED" "$MODE" "$BRI" "$LEDCOUNT" > "$CFG"
		chown ark:ark "$CFG" 2>/dev/null
	}
	case "$1" in
		apply)   if [ "$ENABLED" = "1" ]; then light_on; else set_rgb 0 0; fi ;;
		on)      ENABLED=1; save; light_on ;;
		off)     ENABLED=0; save; set_rgb 0 0 ;;
		mode)    MODE=${2:-$MODE}; save; [ "$ENABLED" = "1" ] && light_on ;;
		bri|count) save ;;
		breathe) ENABLED=1; MODE=19; save; light_on ;;
		suspend) set_rgb 0 0 ;;
		white)   ENABLED=1; MODE=1; save; light_on ;;
		orange)  ENABLED=1; MODE=3; save; light_on ;;
		pink)    ENABLED=1; MODE=2; save; light_on ;;
		status)  echo "LED_TYPE=vortex_gpio ENABLED=$ENABLED MODE=$MODE" ;;
		*)       echo "usage: ledctl {apply|on|off|mode N|suspend|white|orange|pink|status}" >&2; exit 2 ;;
	esac
	exit 0
fi
