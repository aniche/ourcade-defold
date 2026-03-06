-- Network module: wraps Nakama client for multiplayer
-- Usage: local net = require "main.net"

local nakama = require "nakama.nakama"
local defold = require "nakama.engine.defold"

local M = {}

-- Op codes for match messages
M.OP_MOVE = 1           -- player position + animation
M.OP_ATTACK = 2         -- player attack (punch/kick)
M.OP_ENEMY_SPAWN = 3    -- host: new enemy spawned
M.OP_ENEMY_STATE = 4    -- host: batch enemy positions
M.OP_ENEMY_DIED = 5     -- host: enemy killed
M.OP_ENEMY_HIT = 6      -- host: enemy took damage (for flash)
M.OP_CHAR_SELECT = 7    -- player selected character
M.OP_PLAYER_DIED = 8    -- a player died

-- State
M.client = nil
M.socket = nil
M.match_id = nil
M.user_id = nil
M.is_host = false
M.connected = false
M.in_match = false
M.presences = {}         -- user_id -> presence

-- Callbacks
M._on_data = nil
M._on_presence = nil

function M.connect(config, callback)
	M.client = nakama.create_client({
		host = config.host,
		port = config.port,
		use_ssl = config.use_ssl or false,
		username = config.username or "defaultkey",
		password = config.password or "",
		engine = defold,
	})

	nakama.sync(function()
		-- Authenticate with device ID
		local device_id = defold.uuid()
		local result = nakama.authenticate_device(M.client, {
			id = device_id,
			create = true,
			username = "player_" .. device_id:sub(1, 6),
		})

		if result.error then
			print("Net: auth failed - " .. tostring(result.error.message))
			if callback then callback(false) end
			return
		end

		M.user_id = result.user_id
		nakama.set_bearer_token(M.client, result.token)
		print("Net: authenticated as " .. M.user_id)

		-- Create socket
		M.socket = nakama.create_socket(M.client)

		nakama.on_matchdata(M.socket, function(message)
			if M._on_data then
				local data_str = message.match_data.data
				local ok, data = pcall(json.decode, data_str)
				if ok then
					M._on_data(
						message.match_data.op_code,
						data,
						message.match_data.presence
					)
				end
			end
		end)

		nakama.on_matchpresence(M.socket, function(message)
			local event = message.match_presence_event
			if event.joins then
				for _, p in ipairs(event.joins) do
					M.presences[p.user_id] = p
				end
			end
			if event.leaves then
				for _, p in ipairs(event.leaves) do
					M.presences[p.user_id] = nil
				end
			end
			if M._on_presence then
				M._on_presence(event.joins, event.leaves)
			end
		end)

		local ok = nakama.socket_connect(M.socket)
		if ok then
			M.connected = true
			print("Net: socket connected")
			if callback then callback(true) end
		else
			print("Net: socket connection failed")
			if callback then callback(false) end
		end
	end)
end

function M.create_room(callback)
	if not M.connected then
		if callback then callback(false) end
		return
	end

	nakama.sync(function()
		local result = nakama.socket_match_create(M.socket)
		if result.error then
			print("Net: create room failed")
			if callback then callback(false) end
			return
		end

		M.match_id = result.match.match_id
		M.is_host = true
		M.in_match = true
		M.presences = {}
		if result.match.presences then
			for _, p in ipairs(result.match.presences) do
				M.presences[p.user_id] = p
			end
		end

		print("Net: room created - " .. M.match_id)
		if callback then callback(true, M.match_id) end
	end)
end

function M.join_room(match_id, callback)
	if not M.connected then
		if callback then callback(false) end
		return
	end

	nakama.sync(function()
		local result = nakama.socket_match_join(M.socket, match_id)
		if result.error then
			print("Net: join room failed")
			if callback then callback(false) end
			return
		end

		M.match_id = result.match.match_id
		M.is_host = false
		M.in_match = true
		M.presences = {}
		if result.match.presences then
			for _, p in ipairs(result.match.presences) do
				M.presences[p.user_id] = p
			end
		end

		print("Net: joined room - " .. M.match_id)
		if callback then callback(true, M.match_id) end
	end)
end

function M.list_rooms(callback)
	if not M.connected then
		if callback then callback({}) end
		return
	end

	nakama.sync(function()
		local result = nakama.match_list(M.client, 10)
		local rooms = {}
		if result and result.matches then
			for _, match in ipairs(result.matches) do
				table.insert(rooms, {
					match_id = match.match_id,
					size = match.size or 0,
				})
			end
		end
		if callback then callback(rooms) end
	end)
end

function M.send(op_code, data)
	if M.socket and M.match_id then
		nakama.socket_match_data_send(M.socket, M.match_id, op_code, json.encode(data))
	end
end

function M.on_data(callback)
	M._on_data = callback
end

function M.on_presence(callback)
	M._on_presence = callback
end

function M.tick()
	if M.client then
		nakama.tick(M.client)
	end
	if M.socket then
		nakama.tick(M.socket)
	end
end

return M
