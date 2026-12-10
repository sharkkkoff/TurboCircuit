# Exporte les circuits et les voitures de la version Godot (game.gd) vers src/ReplicatedStorage/TurboCircuit/TrackData.lua
# Usage : python tools/export_config.py
import io, re, os

HERE = os.path.dirname(os.path.abspath(__file__))
GD = os.path.join(HERE, "..", "..", "..", "godot", "turbo-circuit", "game.gd")
OUT = os.path.join(HERE, "..", "src", "ReplicatedStorage", "TurboCircuit", "TrackData.lua")


def block(src, name):
    a = src.index("var %s: Array = [" % name)
    depth = 0
    for i in range(src.index("[", a), len(src)):
        ch = src[i]
        if ch == "[":
            depth += 1
        elif ch == "]":
            depth -= 1
            if depth == 0:
                return src[src.index("[", a): i + 1]
    raise ValueError(name)


def to_lua(gd):
    s = re.sub(r'Color\("([0-9a-fA-F]{6})"\)', r'"\1"', gd)
    s = re.sub(r'"([A-Za-z_][A-Za-z0-9_]*)":\s*', r'\1 = ', s)
    s = s.replace("[", "{").replace("]", "}")
    s = s.replace("true", "true").replace("false", "false")
    s = re.sub(r"(\d)\.0\b", r"\1", s)
    return s


src = io.open(GD, encoding="utf-8").read()
tracks = to_lua(block(src, "TRACKS"))
cars = to_lua(block(src, "CARS"))
out = """-- GÉNÉRÉ AUTOMATIQUEMENT par tools/export_config.py depuis la version Godot (game.gd). Ne pas modifier à la main :
-- changez game.gd puis relancez le script, ou éditez Config.lua pour les réglages propres à Roblox.
-- Unités de simulation : 1 u = 10 cm (voir Config.STUD).
local TrackData = {}

TrackData.TRACKS = %s

TrackData.CARS = %s

return TrackData
""" % (tracks, cars)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
io.open(OUT, "w", encoding="utf-8", newline="\n").write(out)
print("ok", OUT)
