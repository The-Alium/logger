local LocalPlayer = LocalPlayer
local cv_dev = GetConVar("developer")
ALIUM_LOGER_DATA = ALIUM_LOGER_DATA or {
	date = {}
}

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

local function tabToSpace(str)
	return string.gsub(str, "\t", "    ")
end

local function formatConnects(tbl)
	local t = "["

	for _, v in ipairs(tbl) do 
		t = t .. "\n" .. "\t\t" .. os.date("%H:%M:%S - %d/%m/%Y", v)
	end	

	t = t .. "\n]"

	return t
end

local function formatedTime(seconds)
    local hours = math.floor((seconds % (86400)) / (3600))
    local minutes = math.floor((seconds % (3600)) / 60)
  
    local result = string.format("%02d:%02d", hours, minutes)
    return result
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

hook.Add("HUDPaint", "DebugAliumLoger", function() 
	local ply = LocalPlayer()

	if cv_dev:GetInt() == 6 then
		local curtime = CurTime() - ply:GetNW2Float("AliumLogger_Cur")

		draw.SimpleText("CURTIME: ".. string.ToMinutesSeconds(curtime), "DermaLarge", 100, ScrH() * 0.5, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText("TOTAL: ".. string.ToMinutesSeconds(curtime + ply:GetNW2Float("AliumLogger_Total", 0)), "DermaLarge", 100, ScrH() * 0.55, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
					
end)

net.Receive("alium_log.send", function() 
	print(net.ReadString())
end)

net.Receive("alium_log.get", function() 
	local tbl = ReadCompressTable()
	local date = net.ReadString()

	ALIUM_LOGER_DATA.lastData = tbl

	hook.Run("AliumLogerGet", tbl, date)
end)

net.Receive("alium_log.date", function() 
	local tbl = ReadCompressTable()
	local tbl2 = {}

	for k, v in ipairs(tbl) do 
		tbl2[v] = k
	end	

	table.sort(tbl, function(v1, v2) 
		local tbl1 = string.Explode(".", v1.date, false)
		tbl1[1] = tonumber(tbl1[1])
		tbl1[2] = tonumber(tbl1[2])

		if #tbl1[3] <= 2 then
			tbl1[3] = tonumber(tbl1[3])
			tbl1[3] = 2000 + tbl1[3]
		end		

		local date1 = os.time({
			day = tbl1[2],
			year = tbl1[3],
			month = tbl1[1],
		})

		--date 2

		local tbl2 = string.Explode(".", v2.date, false)
		tbl2[1] = tonumber(tbl2[1])
		tbl2[2] = tonumber(tbl2[2])

		if #tbl2[3] <= 2 then
			tbl2[3] = tonumber(tbl2[3])
			tbl2[3] = 2000 + tbl2[3]
		end	

		local date2 = os.time({
			day = tbl2[2],
			year = tbl2[3],
			month = tbl2[1],
		})

		return date1 > date2
	end)

	ALIUM_LOGER_DATA.date = tbl
	ALIUM_LOGER_DATA.dateValueKey = tbl2

	hook.Run("AliumLogerDateUpdate", tbl)
end)

if IsValid(VGUI_ALIUM) then
	VGUI_ALIUM:Remove()
end



concommand.Add("alium_log", function() 
	local ply = LocalPlayer()

	if IsValid(VGUI_ALIUM) then
		local vis = VGUI_ALIUM:IsVisible()
		vis = !vis

		VGUI_ALIUM:SetVisible(vis)

		if vis then
			VGUI_ALIUM:MakePopup()
		end

		VGUI_ALIUM:RebuildListDates(ALIUM_LOGER_DATA.date, VGUI_ALIUM.listView:GetValue():lower()) 

		return
	end

	VGUI_ALIUM = vgui.Create("DFrame")
	VGUI_ALIUM:SetSize(500, 600)
	VGUI_ALIUM:MakePopup()
	VGUI_ALIUM:SetTitle("Alium logs")
	VGUI_ALIUM:Center()
	VGUI_ALIUM:SetDeleteOnClose(false)

	VGUI_ALIUM.infoPanels = {}

	VGUI_ALIUM.find = vgui.Create("DTextEntry", VGUI_ALIUM)
	VGUI_ALIUM.find:Dock(TOP)
	VGUI_ALIUM.find:SetTall(22)
	VGUI_ALIUM.find:SetPlaceholderText("Find")
	VGUI_ALIUM.find.OnEnter = function(self) 
		VGUI_ALIUM:RebuildListDates(ALIUM_LOGER_DATA.date, self:GetValue():lower()) 
	end

	VGUI_ALIUM.listView = vgui.Create("DListView", VGUI_ALIUM)
	VGUI_ALIUM.listView:Dock(TOP)
	VGUI_ALIUM.listView:DockMargin(0, 5, 0, 0)
	VGUI_ALIUM.listView:SetTall(VGUI_ALIUM:GetTall() - VGUI_ALIUM.find:GetTall() - 50)
	VGUI_ALIUM.listView:SetMultiSelect(false)
	VGUI_ALIUM.listView:AddColumn("Date")
	VGUI_ALIUM.listView:AddColumn("Last gamemode")
	VGUI_ALIUM.listView:SortByColumn(1, true)

	VGUI_ALIUM.listView.OnRowSelected = function(self, index, pnl) 
		local date = pnl:GetColumnText(1)

		net.Start("alium_log.get")
			net.WriteString(date)
		net.SendToServer()
	end

	VGUI_ALIUM.RebuildListDates = function(self, tbl, find) 
		for i = 1, #self.listView:GetLines() do 
			self.listView:RemoveLine(i)
		end

		if find and utf8.len(find) < 2 then
			find = nil
		end

		if find == "" then
			find = nil
		end

		if find == " " then
			find = nil
		end

		for k, v in ipairs(tbl) do
			if find then
				if !string.find(v.date .. " " .. v.nameGamemode:lower(), find, 1, true) then
					continue
				end
			end

			self.listView:AddLine(string.StripExtension(v.date), v.nameGamemode)
		end
	end 

	--[[-------------------------------------------------------------------------
	infoText
	---------------------------------------------------------------------------]]

	net.Start("alium_log.date")
	net.SendToServer()

	hook.Add("AliumLogerDateUpdate", "VGUI_ALIUM", function(tbl) 
		if IsValid(VGUI_ALIUM) then
			VGUI_ALIUM:RebuildListDates(tbl)
		end
	end)

	hook.Add("AliumLogerGet", "VGUI_ALIUM", function(tbl, date) 
		if IsValid(VGUI_ALIUM) then
			local nameGamemode = "unknown"

			if tbl["GAME_DATA"] then
				nameGamemode = tbl["GAME_DATA"]["gamemodes"][tbl["GAME_DATA"]["gamemodeCurrent"]]
			end

			local win = vgui.Create("DFrame")
			win:SetSize(400, 500)
			win:MakePopup()
			win:SetTitle(date .. " | Last gamemode: " .. nameGamemode)
			win:SetPos(#VGUI_ALIUM.infoPanels * 400)
			win.OnRemove = function(self) 
				if IsValid(VGUI_ALIUM) then
					table.RemoveByValue(VGUI_ALIUM.infoPanels, self)
				end
			end

			win.panel = vgui.Create("Panel", win)
			win.panel:Dock(BOTTOM)
			win.panel:SetTall(22)

			win.panel.copy = vgui.Create("DButton", win.panel)
			win.panel.copy:Dock(LEFT)
			win.panel.copy:SetText("Copy")
			win.panel.copy:DockMargin(0, 0, 0, 0)
			win.panel.copy.DoClick = function(self) 
				SetClipboardText(win.text:GetValue())

			end
			win.panel.copy = vgui.Create("DButton", win.panel)
			win.panel.copy:Dock(LEFT)
			win.panel.copy:SetText("Print")
			win.panel.copy:DockMargin(0, 0, 0, 0)
			win.panel.copy.DoClick = function(self) 
				print(win.text:GetValue())
			end

			win.panel.json = vgui.Create("DButton", win.panel)
			win.panel.json:Dock(RIGHT)
			win.panel.json:SetText("JSON mode")
			win.panel.json:SizeToContents()
			win.panel.json.DoClick = function(self) 
				local json = util.TableToJSON(tbl, true)
				json = tabToSpace(json)

				win.text:SetText(json)
			end

			win.panel.luaTable = vgui.Create("DButton", win.panel)
			win.panel.luaTable:Dock(RIGHT)
			win.panel.luaTable:SetText("Lua table mode")
			win.panel.luaTable:SizeToContents()
			win.panel.luaTable.DoClick = function(self) 
				local t = table.ToString(tbl, _, true)
				t = tabToSpace(t)

				win.text:SetText(t)
			end

			win.panel.defaulMode = vgui.Create("DButton", win.panel)
			win.panel.defaulMode:Dock(RIGHT)
			win.panel.defaulMode:SetText("Default mode")
			win.panel.defaulMode:SizeToContents()
			win.panel.defaulMode.DoClick = function(self) 
				local text = ""

				for k, v in pairs(tbl) do 
					if k == "GAME_DATA" then
						continue
					end

					local ply2 = player.GetBySteamID(v.steamid)
					local time = v.totaltime

					if IsValid(ply2) then
						local time_cur = CurTime() - ply2:GetNW2Float("AliumLogger_Cur", CurTime())

						time = time_cur + time
					end

					text = text .. string.format(msg_format, v.nick, v.steamid, v.steamid64, formatConnects(v.disconnects), formatConnects(v.connects or {}), formatedTime(time), os.date("%H:%M:%S - %d/%m/%Y", v.firstconnect))
					text = text .. "\n\n"				
				end

				text = tabToSpace(text)

				text = date .." | " .. nameGamemode .. "\n\n" .. text

				win.text:SetText(text)
			end
		

			win.text = vgui.Create("DTextEntry", win)
			win.text:Dock(FILL)
			win.text:SetTall()
			win.text:SetMultiline(true)
			win.text:SetVerticalScrollbarEnabled(true)
			win.text:SetTabbingDisabled(false)
			win.text:SetDisabled(true)

			win.panel.defaulMode:DoClick()

			table.insert(VGUI_ALIUM.infoPanels, win)
		end
	end)
end)