--!strict
-- Server entry point. Order matters: remotes -> city & towers -> leaderboards -> game loop.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
require(Shared.Net) -- creates ReplicatedStorage.Remotes

local Services = script.Parent.Services
local PlotService = require(Services.PlotService)
local LeaderboardService = require(Services.LeaderboardService)
local GameService = require(Services.GameService)
local MonetizationService = require(Services.MonetizationService)

Players.CharacterAutoLoads = true

MonetizationService.resolve()
PlotService.init()
LeaderboardService.start()
GameService.start()

print("[Office Boss Tycoon] server ready")
