# Génère des commandes à coller dans la barre de commande de Studio pour mettre à jour une place existante
# (utile quand « Insérer depuis un fichier » n'est pas disponible, par ex. en édition collaborative).
# Usage : python tools/studio_installer.py <dossier de sortie>
#   -> un fichier .lua par script (remplace sa Source, le crée s'il manque) + kit.lua (recrée ServerStorage.DesertKit
#      à partir des maillages déjà mis en ligne, sans nouvel import).
import io, os, sys
import xml.etree.ElementTree as ET

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
for old in os.listdir(OUT):  # pas de vieux fichiers numérotés autrement
    if old.endswith(".lua"):
        os.remove(os.path.join(OUT, old))

# (chemin du fichier, expression Lua du parent, nom, classe)
SCRIPTS = []
for rel, parent in [("src/ReplicatedStorage/TurboCircuit", "game.ReplicatedStorage.TurboCircuit"),
                    ("src/ServerScriptService/TurboCircuit", "game.ServerScriptService.TurboCircuit")]:
    for fn in sorted(os.listdir(os.path.join(ROOT, rel))):
        if fn.endswith(".server.lua"):
            SCRIPTS.append((os.path.join(rel, fn), parent, fn[:-11], "Script"))
        elif fn.endswith(".lua"):
            SCRIPTS.append((os.path.join(rel, fn), parent, fn[:-4], "ModuleScript"))
rc = "src/StarterPlayer/StarterPlayerScripts/RaceClient"
SCRIPTS.append((rc + "/init.client.lua", "game.StarterPlayer.StarterPlayerScripts", "RaceClient", "LocalScript"))
SCRIPTS.append((rc + "/Hud.lua", "game.StarterPlayer.StarterPlayerScripts.RaceClient", "Hud", "ModuleScript"))


def long_string(src):
    level = 1
    while ("]" + "=" * level + "]") in src:
        level += 1
    eq = "=" * level
    return "[" + eq + "[\n" + src + "]" + eq + "]"


for k, (path, parent, name, cls) in enumerate(SCRIPTS, 1):
    src = io.open(os.path.join(ROOT, path), encoding="utf-8").read()
    lua = ("local p=%s local s=p:FindFirstChild('%s') if not s then s=Instance.new('%s') s.Name='%s' s.Parent=p end "
           "s.Source=%s print('maj %s', #s.Source)") % (parent, name, cls, name, long_string(src), name)
    if cls == "ModuleScript":
        # Studio garde l'ancien module en cache (require) : on le remplace par une copie neuve
        lua += " local c=s:Clone() c.Parent=p s:Destroy()"
    io.open(os.path.join(OUT, "%02d_%s.lua" % (k, name)), "w", encoding="utf-8", newline="\n").write(lua)

# ---- kit : une ligne par MeshPart (groupe, nom, maillage, CFrame, taille)
tree = ET.parse(os.path.join(ROOT, "assets", "DesertKit.rbxmx"))
root = tree.getroot().find("Item")


def props(item):
    return {p.get("name"): p for p in item.find("Properties")}


def nums(el, keys):
    return [float(el.find(k).text) for k in keys]


rows = []
for group in root.findall("Item"):
    gname = props(group)["Name"].text
    for mp in group.iter("Item"):
        if mp.get("class") != "MeshPart":
            continue
        pr = props(mp)
        uri = pr["MeshContent"].find("uri").text
        cf = nums(pr["CFrame"], ["X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"])
        sz = nums(pr["size"], ["X", "Y", "Z"])
        rows.append("{'%s','%s','%s',{%s},{%s}}" % (gname, pr["Name"].text, uri, ",".join("%.4f" % v for v in cf), ",".join("%.4f" % v for v in sz)))
kit = ("local AS=game:GetService('AssetService') local old=game.ServerStorage:FindFirstChild('DesertKit') if old then old:Destroy() end "
       "local K=Instance.new('Model') K.Name='DesertKit' local G={} local n=0 "
       "for _,r in ipairs({" + ",".join(rows) + "}) do "
       "local g=G[r[1]] if not g then g=Instance.new('Model') g.Name=r[1] g.Parent=K G[r[1]]=g end "
       "local ok,m=pcall(function() return AS:CreateMeshPartAsync(r[3]) end) "
       "if ok then m.Name=r[2] m.Anchored=true m.Size=Vector3.new(table.unpack(r[5])) m.CFrame=CFrame.new(table.unpack(r[4])) m.Parent=g n+=1 "
       "else warn('maillage', r[3], m) end end "
       "K.Parent=game.ServerStorage print('kit recree', n, 'pieces')")
io.open(os.path.join(OUT, "kit.lua"), "w", encoding="utf-8", newline="\n").write(kit)
print(len(SCRIPTS), "scripts +", len(rows), "pièces du kit ->", OUT)

# 99_refresh.lua : recrée tous les ModuleScripts (Studio garde en cache les modules déjà chargés, y compris
# ceux qu'un module à jour a requis avant) : à coller après une mise à jour partielle.
refresh = ("local n=0 for _,root in ipairs({game.ReplicatedStorage.TurboCircuit,game.ServerScriptService.TurboCircuit,"
           "game.StarterPlayer.StarterPlayerScripts.RaceClient}) do for _,m in ipairs(root:GetChildren()) do "
           "if m:IsA('ModuleScript') then local c=m:Clone() c.Parent=m.Parent m:Destroy() n+=1 end end end "
           "print('modules rafraichis', n)")
io.open(os.path.join(OUT, "99_refresh.lua"), "w", encoding="utf-8", newline="\n").write(refresh)
