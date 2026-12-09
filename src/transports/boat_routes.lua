local Ferries = require("src/transports/boat_data/ferries")
local ApeAtoll = require("src/transports/boat_data/ape_atoll")
local GnomeGliders = require("src/transports/boat_data/gnome_gliders")
local Morytania = require("src/transports/boat_data/morytania")
local Network = require("src/transports/boat_data/network")
local Canoes = require("src/transports/boat_data/canoes")
local Charter = require("src/transports/boat_data/charter")

local routes = {}
Ferries.Append(routes)
ApeAtoll.Append(routes)
GnomeGliders.Append(routes)
Morytania.Append(routes)
Network.Complete(routes, "myreque_boat")
Network.Complete(routes, "gnome_glider")
Canoes.Append(routes)
Charter.Append(routes)

return { routes = routes, charterPorts = Charter.ports, canoeStations = Canoes.stations }
