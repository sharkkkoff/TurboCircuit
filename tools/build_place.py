# Assemble les sources (convention Rojo) en une place Roblox Studio : TurboCircuit.rbxlx
# Usage : python tools/build_place.py
#   *.server.lua -> Script, *.client.lua -> LocalScript, *.lua -> ModuleScript,
#   init.*.lua dans un dossier -> le dossier devient ce script, *.model.json -> instance {"ClassName": ...}
import io, json, os
from xml.sax.saxutils import escape

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
OUT = os.path.join(ROOT, "TurboCircuit.rbxlx")

ref_n = [0]


def ref():
    ref_n[0] += 1
    return "RBX%08X" % ref_n[0]


def cdata(s):
    return "<![CDATA[" + s.replace("]]>", "]]]]><![CDATA[>") + "]]>"


def item(cls, name, props="", children=""):
    return '<Item class="%s" referent="%s"><Properties><string name="Name">%s</string>%s</Properties>%s</Item>\n' % (
        cls, ref(), escape(name), props, children)


def script_class(fn):
    if fn.endswith(".server.lua"):
        return "Script", fn[:-len(".server.lua")]
    if fn.endswith(".client.lua"):
        return "LocalScript", fn[:-len(".client.lua")]
    if fn.endswith(".lua"):
        return "ModuleScript", fn[:-len(".lua")]
    return None, None


def source_prop(path):
    src = io.open(path, encoding="utf-8").read()
    return '<ProtectedString name="Source">%s</ProtectedString>' % cdata(src)


def build_dir(path, name):
    entries = sorted(os.listdir(path))
    init = [e for e in entries if e.startswith("init.") and e.endswith(".lua")]
    children = ""
    for e in entries:
        if e in init:
            continue
        children += build_path(os.path.join(path, e), e)
    if init:
        cls, _ = script_class(init[0])
        return item(cls, name, source_prop(os.path.join(path, init[0])), children)
    return item("Folder", name, "", children)


def build_path(path, fn):
    if os.path.isdir(path):
        return build_dir(path, fn)
    if fn.endswith(".model.json"):
        d = json.load(io.open(path, encoding="utf-8"))
        return item(d["ClassName"], fn[:-len(".model.json")])
    cls, name = script_class(fn)
    if cls:
        return item(cls, name, source_prop(path))
    return ""


proj = json.load(io.open(os.path.join(ROOT, "default.project.json"), encoding="utf-8"))
tree = proj["tree"]

SERVICE_PROPS = {
    "Players": '<bool name="CharacterAutoLoads">false</bool>',
    "Lighting": '<token name="Technology">4</token>',  # Future
    "Workspace": '<bool name="StreamingEnabled">false</bool>',
}


def build_node(name, node):
    children = ""
    for k, v in node.items():
        if k.startswith("$"):
            continue
        if "$path" in v:
            children += build_path(os.path.join(ROOT, v["$path"]), k)
        else:
            children += build_node(k, v)
    cls = node.get("$className", name)
    return item(cls, name, SERVICE_PROPS.get(name, ""), children)


body = ""
for k, v in tree.items():
    if k.startswith("$"):
        continue
    if "$path" in v:
        body += build_path(os.path.join(ROOT, v["$path"]), k)
    else:
        body += build_node(k, v)

# Kit 3D du désert (importé dans Studio puis enregistré dans assets/DesertKit.rbxmx) -> ServerStorage
import re
KIT = os.path.join(ROOT, "assets", "DesertKit.rbxmx")
shared = ""
if os.path.exists(KIT):
    kit = io.open(KIT, encoding="utf-8").read()
    inner = kit[kit.index(">", kit.index("<roblox")) + 1: kit.rindex("</roblox>")]
    m = re.search(r"<SharedStrings>.*?</SharedStrings>", inner, re.S)
    if m:
        shared = m.group(0)
        inner = inner.replace(shared, "")
    inner = re.sub(r"<Meta[^>]*>.*?</Meta>|<External>.*?</External>", "", inner, flags=re.S)
    body += item("ServerStorage", "ServerStorage", "", inner)
    print("kit du désert inclus dans ServerStorage")

xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
       'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n' + body + shared + "</roblox>\n")
io.open(OUT, "w", encoding="utf-8", newline="\n").write(xml)
print("ok", OUT, "%d instances" % ref_n[0])

# Modèles à insérer dans une place existante (clic droit sur le service > Insérer depuis un fichier)
EXPORTS = [
    ("ReplicatedStorage", "src/ReplicatedStorage/TurboCircuit", "TurboCircuit"),
    ("ServerScriptService", "src/ServerScriptService/TurboCircuit", "TurboCircuit"),
    ("StarterPlayerScripts", "src/StarterPlayer/StarterPlayerScripts/RaceClient", "RaceClient"),
]
os.makedirs(os.path.join(ROOT, "import"), exist_ok=True)
for service, rel, name in EXPORTS:
    body = build_path(os.path.join(ROOT, rel), name)
    model = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
             'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n' + body + "</roblox>\n")
    path = os.path.join(ROOT, "import", "%s__%s.rbxmx" % (service, name))
    io.open(path, "w", encoding="utf-8", newline="\n").write(model)
    print("ok", path)

# copie du kit du désert pour l'insérer dans un jeu existant (ServerStorage > Insérer depuis un fichier)
if os.path.exists(KIT):
    import shutil
    shutil.copyfile(KIT, os.path.join(ROOT, "import", "ServerStorage__DesertKit.rbxmx"))
    print("ok", os.path.join(ROOT, "import", "ServerStorage__DesertKit.rbxmx"))
