-- À coller dans la barre de commande de Studio (mode édition), puis enregistrer la place.
-- Crée les matériaux texturés du jeu (images envoyées par l'Importeur 3D, voir assets/TextureKit_ids.txt)
-- et remplace les matériaux de base partout (pièces et terrain). Les MaterialVariant ne sont modifiables
-- qu'en mode édition, d'où ce script plutôt qu'un script de jeu.
local MS = game:GetService("MaterialService")
local T = {
	-- nom, matériau de base, couleur, normale, rugosité, métal, studs par motif, remplacer le matériau de base
	{ "TC_asphalte", Enum.Material.Asphalt, 126643372301684, 120213467807284, 131951212392617, 76829496262737, 14, true },
	{ "TC_beton", Enum.Material.Concrete, 137948735796415, 71715779179389, 88045812564627, 76829496262737, 12, true },
	{ "TC_metal", Enum.Material.Metal, 123018549937898, 114840327563192, 126550189673358, 72340555202197, 6, true },
	-- peinture : seulement les carrosseries (CarModel règle MaterialVariant = "TC_peinture")
	{ "TC_peinture", Enum.Material.SmoothPlastic, 132845864819417, 86072022470855, 115235732649087, 131521801529726, 4, false },
}
for _, t in ipairs(T) do
	local v = MS:FindFirstChild(t[1]) or Instance.new("MaterialVariant")
	v.Name = t[1]
	v.BaseMaterial = t[2]
	v.ColorMap = "rbxassetid://" .. t[3]
	v.NormalMap = "rbxassetid://" .. t[4]
	v.RoughnessMap = "rbxassetid://" .. t[5]
	v.MetalnessMap = "rbxassetid://" .. t[6]
	v.StudsPerTile = t[7]
	v.Parent = MS
	if t[8] then
		MS:SetBaseMaterialOverride(t[2], t[1])
	end
end
local scene = workspace:FindFirstChild("Scene")
if scene and scene:FindFirstChild("Tex_asphalte") then
	scene:Destroy() -- les plans importés ne servaient qu'à envoyer les images
end
print("textures installées", #MS:GetChildren())
