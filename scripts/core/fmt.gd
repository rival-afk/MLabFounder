extends RefCounted
## Number formatting for the Russian UI. Money uses compact suffixes: $1.23K, $4.56M, $7.89B, $1.23T.


static func _sig3(x: float) -> String:
	# 3 significant digits: 1.23 / 12.3 / 123
	if x >= 100.0:
		return str(roundi(x))
	if x >= 10.0:
		return "%.1f" % x
	return "%.2f" % x


static func compact(value: float) -> String:
	var a: float = absf(value)
	var s: String = ""
	if a >= 1.0e12:
		s = _sig3(a / 1.0e12) + "T"
	elif a >= 1.0e9:
		s = _sig3(a / 1.0e9) + "B"
	elif a >= 1.0e6:
		s = _sig3(a / 1.0e6) + "M"
	elif a >= 1.0e3:
		s = _sig3(a / 1.0e3) + "K"
	elif a >= 100.0:
		s = str(roundi(a))
	elif a >= 10.0:
		s = "%.1f" % a
	else:
		s = "%.2f" % a
	return ("-" if value < 0.0 else "") + s


static func money(value: float) -> String:
	if absf(value) < 0.005:
		return "$0"
	return ("-$" if value < 0.0 else "$") + compact(absf(value))


static func money_signed(value: float) -> String:
	if absf(value) < 0.005:
		return "$0"
	return ("+$" if value > 0.0 else "-$") + compact(absf(value))


static func rate(value: float) -> String:
	## e.g. "+$237/с" or "-$12.3/с"
	if absf(value) < 0.05:
		return "$0/с"
	return ("+" if value > 0.0 else "-") + "$" + compact(absf(value)) + "/с"


static func tps(tps_k: float) -> String:
	## Input is in K tokens/s.
	var a: float = absf(tps_k)
	if a >= 1000.0:
		return "%.2fM TPS" % (tps_k / 1000.0)
	if a >= 100.0:
		return "%dK TPS" % roundi(tps_k)
	if a >= 10.0:
		return "%.1fK TPS" % tps_k
	if a >= 0.001:
		return "%.2fK TPS" % tps_k
	return "0 TPS"


static func heat_k(value: float) -> String:
	## Heat / cooling in K: 4.0K, 12K, 0.85K
	if absf(value) >= 100.0:
		return "%dK" % roundi(value)
	if absf(value) >= 10.0:
		return "%.1fK" % value
	return "%.2fK" % value


static func power(mw: float) -> String:
	return "%.2f МВт" % mw


static func duration(seconds: float) -> String:
	var total: int = maxi(0, int(ceil(seconds)))
	var h: int = total / 3600
	var m: int = (total % 3600) / 60
	var s: int = total % 60
	if h > 0:
		return "%d:%02d:%02d" % [h, m, s]
	return "%d:%02d" % [m, s]


static func percent(fraction: float) -> String:
	return "%d%%" % roundi(fraction * 100.0)


static func plural(n: int, forms: Array) -> String:
	## forms = [one, few, many]
	var n_abs: int = absi(n)
	var mod10: int = n_abs % 10
	var mod100: int = n_abs % 100
	if mod10 == 1 and mod100 != 11:
		return str(forms[0])
	if mod10 >= 2 and mod10 <= 4 and (mod100 < 12 or mod100 > 14):
		return str(forms[1])
	return str(forms[2])
