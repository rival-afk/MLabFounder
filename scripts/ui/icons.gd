extends RefCounted
## Tiny inline SVG icon set (Lucide-style outlines, MIT). Rendered through ThorVG at runtime,
## so the project ships no bitmap icons.

static var _cache: Dictionary = {}

const PATHS := {
	"map": '<path d="M12 2.2l2.5 7.3 7.3 2.5-7.3 2.5L12 21.8l-2.5-7.3L2.2 12l7.3-2.5z"/>',
	"infra": '<rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><path d="M7 7.5h.01M7 16.5h.01M11 7.5h4M11 16.5h4"/>',
	"models": '<path d="M12 3l9 9-9 9-9-9z"/><path d="M12 8.2l3.8 3.8-3.8 3.8-3.8-3.8z"/>',
	"tech": '<circle cx="6" cy="5" r="2.2"/><circle cx="18" cy="5" r="2.2"/><circle cx="12" cy="19" r="2.2"/><path d="M6 7.2v2.3a3 3 0 003 3h6a3 3 0 003-3V7.2M12 12.5v4.3"/>',
	"market": '<path d="M5 20v-6M12 20V6M19 20V10M3 20h18"/>',
	"contracts": '<rect x="5" y="4" width="14" height="17" rx="2"/><path d="M9 4h6v3H9zM8.5 11h7M8.5 15h5"/>',
	"staff": '<circle cx="12" cy="8" r="3.5"/><path d="M5 20c0-3.6 3.1-6 7-6s7 2.4 7 6"/>',
	"rating": '<path d="M8 4h8v5a4 4 0 01-8 0z"/><path d="M8 6H5a3 3 0 003 3M16 6h3a3 3 0 01-3 3M12 13v4M8.5 20h7"/>',
	"settings": '<path d="M4 6h9M18 6h2M4 12h2M11 12h9M4 18h7M16 18h4"/><circle cx="15.5" cy="6" r="2"/><circle cx="8.5" cy="12" r="2"/><circle cx="13.5" cy="18" r="2"/>',
	"close": '<path d="M6 6l12 12M18 6L6 18"/>',
	"plus": '<path d="M12 5v14M5 12h14"/>',
	"bolt": '<path d="M13 2L4 14h7l-1 8 9-12h-7z"/>',
	"cooling": '<circle cx="12" cy="12" r="2"/><path d="M12 2v6M12 16v6M2 12h6M16 12h6M5 5l4 4M15 15l4 4M19 5l-4 4M9 15l-4 4"/>',
	"chip": '<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"/>',
	"expand": '<path d="M9 4H4v5M15 4h5v5M9 20H4v-5M15 20h5v-5"/>',
	"trash": '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v6M14 11v6"/>',
	"clock": '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
	"flame": '<path d="M12 3c1 3 5 4.5 5 9a5 5 0 01-10 0c0-2 1-3 2-4 0 2 1 3 2 3 0-3 0-5 1-8z"/>',
	"info": '<circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5h.01"/>',
	"reset": '<path d="M4 4v6h6"/><path d="M4.5 15a8 8 0 103-9.5L4 10"/>',
	"external": '<path d="M14 4h6v6M20 4l-9 9M10 5H5v14h14v-5"/>',
	"check": '<path d="M5 12.5l4.5 4.5L19 7"/>',
	"shield": '<path d="M12 3l8 3v6c0 4.5-3.2 7.8-8 9-4.8-1.2-8-4.5-8-9V6z"/>',
	"building": '<path d="M4 21V8l8-5 8 5v13M9 21v-5h6v5M8 11h.01M12 11h.01M16 11h.01M8 14h.01M16 14h.01"/>',
	"save": '<path d="M5 3h11l3 3v15H5z"/><path d="M8 3v5h7V3M8 21v-7h8v7"/>',
}


static func get_icon(icon_name: String, color: Color, size: int = 20) -> Texture2D:
	var key: String = "%s|%s|%d" % [icon_name, color.to_html(true), size]
	if _cache.has(key):
		return _cache[key]
	var body: String = str(PATHS.get(icon_name, PATHS["info"]))
	var svg: String = ('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" '
		+ 'fill="none" stroke="#%s" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">%s</svg>') % [color.to_html(false), body]
	var img: Image = Image.new()
	var err: int = img.load_svg_from_string(svg, float(size) / 24.0)
	if err != OK:
		return null
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex
