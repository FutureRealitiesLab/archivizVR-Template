## Autoload "ViewerServer": Handy-Viewer im selben WLAN.
##
## Liefert über HTTP die Seite (viewer/index.html) und die Modelle (viewer/haus*.dat) aus und
## schickt auf /pose laufend Ort und Blickrichtung der Kamera, das Modell zur laufenden Szene
## (mit Prüfsumme, damit das Handy nur bei Änderungen neu lädt) sowie bewegte Türen, Fenster und
## Raffstores (Server-Sent Events, der Browser verbindet sich nach Abbrüchen selbst neu). Entgegengenommen wird nur POST /modus/<kürzel>/<0|1>,
## die Schalter für die Modi der Gruppe "spielmodus" (Grusel "sc", Zombies "zo").
## Jeder im selben Netz kann zusehen und schalten.
extends Node

const PORT := 8080
const TAKT := 0.05              # s zwischen zwei Positionsmeldungen
const BROCKEN := 262144         # höchstens so viel je Bild und Verbindung senden
const SEITEN := {
	"/": ["res://viewer/index.html", "text/html; charset=utf-8", ""],
	"/haus.dat": ["res://viewer/haus.dat", "application/octet-stream", "Content-Encoding: gzip\r\n"],
	"/haus_variante.dat": ["res://viewer/haus_variante.dat", "application/octet-stream", "Content-Encoding: gzip\r\n"],
}
const MODELLE: Array[String] = ["haus", "haus_variante"]

## Adresse fürs Handy, "" = kein Netz
var adresse := ""

var _server := TCPServer.new()
var _gaeste: Array[Dictionary] = []   # tcp, anfrage, ausgabe, ab, pose, seit
var _zeit := 0.0
var _stand := {}                      # Modell -> Prüfsumme


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _server.listen(PORT) != OK:
		push_warning("ViewerServer: Port %d nicht frei." % PORT)
		set_process(false)
		return
	for modell in MODELLE:
		var pfad := "res://viewer/%s.dat" % modell
		if FileAccess.file_exists(pfad):
			_stand[modell] = FileAccess.get_md5(pfad)
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or (ip.begins_with("172.") \
				and ip.get_slice(".", 1).to_int() >= 16 and ip.get_slice(".", 1).to_int() <= 31):
			adresse = "http://%s:%d" % [ip, PORT]
			# das übliche Heimnetz bevorzugen, nicht virtuelle Adapter
			if ip.begins_with("192.168."):
				break
	print("ViewerServer: %s" % (adresse if adresse else "kein Netz"))


func _process(delta: float) -> void:
	while _server.is_connection_available():
		_gaeste.append({"tcp": _server.take_connection(), "anfrage": "", "ausgabe": PackedByteArray(),
				"ab": 0, "pose": false, "seit": Time.get_ticks_msec()})
	_zeit += delta
	var meldung := PackedByteArray()
	if _zeit >= TAKT:
		_zeit = 0.0
		meldung = _pose()
	for i in range(_gaeste.size() - 1, -1, -1):
		if not _bediene(_gaeste[i], meldung):
			_gaeste[i].tcp.disconnect_from_host()
			_gaeste.remove_at(i)


func _pose() -> PackedByteArray:
	var kamera := get_viewport().get_camera_3d()
	if kamera == null:
		return PackedByteArray()
	var p := kamera.global_position
	var q := kamera.global_basis.get_rotation_quaternion()
	var modi := {}
	for modus in get_tree().get_nodes_in_group("spielmodus"):
		modi[modus.KUERZEL] = modus.fern_stand()
	var modell: String = MODELLE[1] if "variante" in SceneManager.get_current_scene_path() else MODELLE[0]
	var bewegt := {}
	var raffstores: Array = []
	for teil in get_tree().get_nodes_in_group("viewer_teil"):
		bewegt.merge(teil.viewer_stand())
	for teil in get_tree().get_nodes_in_group("viewer_raffstore"):
		raffstores = teil.viewer_stand()
	return ("data: {\"p\":[%.3f,%.3f,%.3f],\"q\":[%.4f,%.4f,%.4f,%.4f],\"einfach\":%s,\"modi\":%s,\"m\":\"%s\",\"v\":\"%s\",\"b\":%s,\"r\":%s}\n\n"
			% [p.x, p.y, p.z, q.x, q.y, q.z, q.w, XRManager.einfach, JSON.stringify(modi), modell,
			_stand.get(modell, ""), JSON.stringify(bewegt), JSON.stringify(raffstores)]).to_utf8_buffer()


## Der eigene Kopf "X-ArchViz" hält fremde Webseiten fern: Ein Browser schickt ihn nur von der
## Viewer-Seite selbst ohne Rückfrage.
func _schalte(anfrage: String, pfad: String) -> bool:
	if anfrage.findn("\r\nX-ArchViz:") < 0:
		return false
	for modus in get_tree().get_nodes_in_group("spielmodus"):
		if pfad in ["/modus/%s/0" % modus.KUERZEL, "/modus/%s/1" % modus.KUERZEL]:
			modus.fern(pfad.ends_with("1"))
			return true
	return false


## false = Verbindung schließen.
func _bediene(g: Dictionary, meldung: PackedByteArray) -> bool:
	var tcp: StreamPeerTCP = g.tcp
	tcp.poll()
	if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	if g.ausgabe.is_empty() and not g.pose:
		var da := tcp.get_available_bytes()
		if da > 0:
			g.anfrage += tcp.get_data(mini(da, 4096))[1].get_string_from_utf8()
		if "\r\n\r\n" in g.anfrage:
			_antworte(g)
		# wer nichts Sinnvolles schickt, fliegt raus
		return g.anfrage.length() < 8192 and (not g.ausgabe.is_empty() or g.pose
				or Time.get_ticks_msec() - g.seit < 10000)

	if g.pose and g.ausgabe.is_empty():
		g.ausgabe = meldung
		g.ab = 0
	if not g.ausgabe.is_empty():
		var ergebnis := tcp.put_partial_data(g.ausgabe.slice(g.ab, g.ab + BROCKEN))
		if ergebnis[0] != OK:
			return false
		g.ab += ergebnis[1]
		if g.ab >= g.ausgabe.size():
			g.ausgabe = PackedByteArray()
			g.ab = 0
			return g.pose
	return true


func _antworte(g: Dictionary) -> void:
	var zeile: String = g.anfrage.get_slice("\r\n", 0)
	var pfad := zeile.get_slice(" ", 1).get_slice("?", 0)
	if zeile.begins_with("GET ") and pfad == "/pose":
		g.pose = true
		g.ausgabe = ("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-store\r\n"
				+ "Connection: keep-alive\r\n\r\nretry: 1000\n\n").to_utf8_buffer()
		return
	if zeile.begins_with("POST ") and _schalte(g.anfrage, pfad):
		g.ausgabe = "HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n".to_utf8_buffer()
		return
	var inhalt := PackedByteArray()
	var status := "404 Not Found"
	var typ := "text/plain"
	var zusatz := ""
	# nur die festen Einträge, nie ein Pfad aus der Anfrage
	if zeile.begins_with("GET ") and SEITEN.has(pfad):
		inhalt = FileAccess.get_file_as_bytes(SEITEN[pfad][0])
		if not inhalt.is_empty():
			status = "200 OK"
			typ = SEITEN[pfad][1]
			zusatz = SEITEN[pfad][2]
	g.ausgabe = ("HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\n%sCache-Control: no-cache\r\nConnection: close\r\n\r\n"
			% [status, typ, inhalt.size(), zusatz]).to_utf8_buffer() + inhalt
