-- Housemate: vendor prices that Blizzard's catalog text still shows wrong. Blizzard changed them at the vendor only:
-- Voidlight Marl decor in the March 2026 hotfixes, Prey decor halved in 12.1.0 (warcraft.wiki.gg: Hotfixes, and the
-- items' pages). Checked 2026-12-29: two sources that read the vendors agree on each amount.
-- A price Housemate read at the vendor itself (Core/Learn.lua) wins over these.
local _, ns = ...
local P = {}
ns.VendorPrices = P -- [recordID][vendor] = price, in the shape of Core/SourceReader.lua
local function set(vendor, currency, amounts)
    for id, amount in pairs(amounts) do
        P[id] = P[id] or {}
        P[id][vendor] = { { type = "currency", id = currency, amount = amount } }
    end
end
set("Auditor Balwurz", 2815, { [762] = 250, [761] = 250, [1750] = 200 })
set("Boatswain Hardee", 2815, { [4560] = 350, [10853] = 250 })
set("Cataloger Jakes", 2003, { [1177] = 200, [718] = 150, [717] = 150, [1181] = 150, [720] = 500 })
set("Construct Ali'a", 3392, { [7832] = 350, [17459] = 400, [17443] = 600, [17458] = 400, [17442] = 600, [17464] = 400, [17447] = 600, [17457] = 400, [17441] = 600, [17523] = 400, [17521] = 600, [17467] = 400, [17450] = 600, [17455] = 400, [17439] = 600, [17460] = 400, [17444] = 600, [17472] = 400, [17453] = 600, [17474] = 400, [17454] = 600, [17446] = 600, [17452] = 600 })
set("Naynar", 3316, { [8916] = 150, [14967] = 250, [2588] = 150 })
set("Provisioner Aristta", 2657, { [4173] = 4000 })
set("Rae'ana", 2003, { [1177] = 200, [718] = 150, [717] = 150, [1181] = 150, [720] = 500 })
set("Rae'ana", 3316, { [21598] = 500, [22182] = 150, [22181] = 150, [22143] = 250, [22388] = 150, [22183] = 150 })
set("Timicky", 3363, { [27167] = 20 })
set("Void Researcher Anomander", 3316, { [14593] = 150, [15581] = 250, [14632] = 250 })
set("Second Mate Sluggs", 3316, { [25297] = 500, [25299] = 150, [25300] = 250, [25336] = 250, [26196] = 500, [26197] = 250 }) -- no price in the catalog text
P[4022] = { ["Second Chair Pawdo"] = { { type = "currency", id = 1220, amount = 50 }, { type = "money", copper = 300000 } } }
return P
