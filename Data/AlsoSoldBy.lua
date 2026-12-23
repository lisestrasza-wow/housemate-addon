-- Vendors that sell the same decor to each faction. Blizzard's catalog text lists only the ones for the
-- character you play, or "World Vendors". Source: warcraft.wiki.gg decor pages, 2026-12-22.
local _, ns = ...
ns.AlsoSoldBy = {}
local function add(sellers, records) for _, r in ipairs(records) do ns.AlsoSoldBy[r] = sellers end end
add({ { "\"Yen\" Malone", "Founder's Point" }, { "Trevor Grenner", "Founder's Point" } },
    { 520, 521, 582, 584, 586, 771, 772, 773, 1864, 1865, 1866, 1867, 4461, 4465, 4466, 4467, 4468, 4469, 4470, 4471, 4472, 4473, 4474, 4475, 4822, 4823, 4845, 10855, 10856, 12189, 12190, 17868, 17869, 17870, 17871, 17872 })
add({ { "\"Yen\" Malone", "Founder's Point" }, { "Botanist Boh'an", "Razorwind Shores" } },
    { 4451, 4452, 4453, 4454, 4455, 4456, 4457, 4458, 4459, 4460, 4462, 4463, 4464, 4476, 11461, 11479, 11481, 11482, 14382, 14383, 17863, 17864, 17865, 17866, 17867 })
add({ { "Riica", "Stormwind City" }, { "Joruh", "Orgrimmar" } },
    { 3880, 3881, 3890, 3893, 3898, 3899, 3900, 3902, 3903, 3905, 3906, 3907, 9244, 11296 })
add({ { "Gabbi", "Orgrimmar" }, { "Tuuran", "Stormwind City" }, { "Dennia Silvertongue", "Silvermoon City" } },
    { 12244, 12245, 12246, 12249, 12250, 12251, 12252, 12253, 12254, 12255, 12256, 12257, 12258, 12259, 12260, 12261, 12262, 12264, 12265, 14467, 15072, 15144, 15148, 15149, 15151, 15153, 15229, 15547, 15548, 15549, 15550, 15551, 15552, 16813, 16818, 16965, 19688, 19689, 19690, 19691, 20166, 25936, 27076, 27077, 28350 })
add({ { "\"Yen\" Malone", "Founder's Point" }, { "Botanist Boh'an", "Razorwind Shores" }, { "Trevor Grenner", "Founder's Point" } },
    { 4406, 4407, 4408, 17873, 17874, 17918, 17919 })
-- the quest item of Furniture Favor
add({ { "Auditor Balwurz", "Dornogal" }, { "Captain Lancy Revshon", "Stormwind City" }, { "Stone Guard Nargol", "Orgrimmar" } }, { 9242 })
return ns.AlsoSoldBy
