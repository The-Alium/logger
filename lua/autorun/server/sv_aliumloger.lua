local os = os
local file = file
local hook = hook
local util = util
local file = file
local math = math
local table = table
local string = string
local player = player
local concommand = concommand
local ipairs = ipairs
local pairs = pairs
local CurTime = CurTime

local function formatedTime(seconds)
    local hours = math.floor((seconds % (86400)) / (3600))
    local minutes = math.floor((seconds % (3600)) / 60)
  
    local result = string.format("%02d:%02d", hours, minutes)
    return result
end

local function formatConnects(tbl)
	local t = "["

	for _, v in ipairs(tbl) do 
		t = t .. "\n" .. "\t\t" .. os.date("%H:%M:%S - %d/%m/%Y", v)
	end	

	t = t .. "\n]"

	return t
end

local function ReadCompressTable() 
    local bytes = net.ReadUInt(16) 
    local data = net.ReadData(bytes) 
    local json = util.Decompress(data)

    return util.JSONToTable(json)
end

local function WriteCompressTable(t) 
    local t = util.TableToJSON(t)
    local data = util.Compress(t)
    local bytes = #data

    net.WriteUInt(bytes, 16)
    net.WriteData(data, bytes) 
end

local msg_format = [[
Player: %s
	SteamID = %s
	SteamID64 = %s
	Disconnects = %s
	Connects = %s
	Play Time = %s
	First Connect = %s
----------------------
]]

file.CreateDir("alium_log")

local function getData(date)
	date = date or os.date("%m.%d.%Y", os.time())

	local file_name = date .. ".json"

	local data = file.Read("alium_log/"..file_name, "DATA")
	data = data or "[]"
	data = util.JSONToTable(data) or {}

	return data, date
end

local function writeData(data)
	local file_name = os.date("%m.%d.%Y", os.time()) .. ".json"
	file.Write("alium_log/"..file_name, util.TableToJSON(data, true))
end

hook.Add("PlayerInitialSpawn", "AliumLoger", function(ply) 
	local data = getData()

	ply.connect_time = os.time()

	if !ply:IsBot() then
		local ldata = data[ply:SteamID()]
		if !(ldata) then
			data[ply:SteamID()] = {
				nick = ply:Nick(),
				steamid64 = ply:SteamID64(),
				steamid = ply:SteamID(),
				firstconnect = os.time(),
				totaltime = 0,
				disconnects = {},
				connects = {},
			}

			ldata = data[ply:SteamID()]
		end

		ldata.connects = ldata.connects or {}

		table.insert(data[ply:SteamID()].connects, os.time())
		writeData(data)

		ply:SetNW2Float("AliumLogger_Total", data[ply:SteamID()].totaltime)
		ply:SetNW2Float("AliumLogger_Cur", CurTime())
	end

	
end)

local GetNumans = player.GetHumans
hook.Add("ShutDown", "AliumLoger", function() 
	local data = getData()

	for _, ply in ipairs(GetNumans()) do
		local ldata =  data[ply:SteamID()]

		if ldata then
			-- data[ply:SteamID()].totaltime = data[ply:SteamID()].totaltime + (os.time() - (ply.connect_time or 0))

			local curtime = CurTime() - ply:GetNW2Float("AliumLogger_Cur")
			ldata.totaltime = curtime + ply:GetNW2Float("AliumLogger_Total", 0)

			table.insert(ldata.disconnects, os.time()) 
		end
	end
	writeData(data)
end)

hook.Add("PlayerDisconnected", "AliumLoger", function(ply) 
	local data = getData()

	local ldata =  data[ply:SteamID()]

	if !ply:IsBot() and ldata then
		-- data[ply:SteamID()].totaltime = data[ply:SteamID()].totaltime + (os.time() - (ply.connect_time or 0))

		local curtime = CurTime() - ply:GetNW2Float("AliumLogger_Cur")
		ldata.totaltime = curtime + ply:GetNW2Float("AliumLogger_Total", 0)

		table.insert(ldata.disconnects, os.time()) 
		writeData(data)
	end
end)

hook.Add("InitPostEntity", "AliumLoger", function() 
	local data = getData()

	data["GAME_DATA"] = data["GAME_DATA"] or {
		gamemodes = {},
	}

	data["GAME_DATA"]["gamemodes"][engine.ActiveGamemode()] = GAMEMODE.Name
	data["GAME_DATA"]["gamemodeCurrent"] = engine.ActiveGamemode()


	writeData(data)
end)

util.AddNetworkString("alium_log.send")
util.AddNetworkString("alium_log.date")
util.AddNetworkString("alium_log.get")
net.Receive("alium_log.date", function(len, ply) 
	if !ply:IsAdmin() then
		return
	end

	local files = file.Find("alium_log/*.json", "DATA")
	local tbl = {}

	for _, v in ipairs(files) do 
		local data = getData(string.StripExtension(v))
		local nameGamemode = "unknown"
		if data["GAME_DATA"] then
			nameGamemode = data["GAME_DATA"]["gamemodes"][data["GAME_DATA"]["gamemodeCurrent"]]
		end

		local info = {
			date = v,
			data = data or {},
			nameGamemode = nameGamemode,
		}

		table.insert(tbl, info)
	end

	net.Start("alium_log.date")
		WriteCompressTable(tbl)
	net.Send(ply)
end)

net.Receive("alium_log.get", function(len, ply) 
	if !ply:IsAdmin() then
		return
	end

	local date = net.ReadString()
	local data = getData(date)

	if !table.IsEmpty(data) then
		net.Start("alium_log.get")
			WriteCompressTable(data)
			net.WriteString(date)
		net.Send(ply)	
	end
end)

concommand.Add("alium_log_today", function(ply, cmd, args) 
	if IsValid(ply) then
		if !ply:IsSuperAdmin() then
			return
		end
	end

	local data, date = getData(args[1])

	local nameGamemode = data["GAME_DATA"]["gamemodes"][data["GAME_DATA"]["gamemodeCurrent"]]

	net.Start("alium_log.send")
		net.WriteString(nameGamemode .. " | " .. date .. "\n")
	net.Send(ply)

	for k, v in pairs(data) do 
		if k == "GAME_DATA" then
			continue
		end

		local ply2 = player.GetBySteamID(v.steamid)
		local time = v.totaltime

		if IsValid(ply2) then
			local time_cur = CurTime() - ply2:GetNW2Float("AliumLogger_Cur", CurTime())

			time = time_cur + time
		end

		local msg = string.format(msg_format, v.nick, v.steamid, v.steamid64, formatConnects(v.disconnects), formatConnects(v.connects or {}), formatedTime(time), os.date("%H:%M:%S - %d/%m/%Y", v.firstconnect))

		if IsValid(ply) then
			net.Start("alium_log.send")
				net.WriteString(msg)
			net.Send(ply)
		else 
			print(msg)
		end			
	end
end)

print("Alium loger loaded!")