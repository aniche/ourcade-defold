-- Network module: wraps Nakama client for multiplayer
-- Usage: local net = require "main.net"

local nakama = require "nakama.nakama"
local defold = require "nakama.engine.defold"

local M = {}

-- Op code names for logging
local OP_NAMES = {
	[1] = "MOVE", [2] = "ATTACK", [3] = "ENEMY_SPAWN", [4] = "ENEMY_STATE",
	[5] = "ENEMY_DIED", [6] = "ENEMY_HIT", [7] = "CHAR_SELECT", [8] = "PLAYER_DIED",
	[9] = "GAME_START", [10] = "WORLD_STATE", [11] = "PLAYER_HIT",
}

-- Op codes for match messages
M.OP_MOVE = 1           -- player position + animation
M.OP_ATTACK = 2         -- player attack (punch/kick)
M.OP_ENEMY_SPAWN = 3    -- host: new enemy spawned
M.OP_ENEMY_STATE = 4    -- host: batch enemy positions
M.OP_ENEMY_DIED = 5     -- host: enemy killed
M.OP_ENEMY_HIT = 6      -- host: enemy took damage (for flash + HP)
M.OP_CHAR_SELECT = 7    -- player selected character
M.OP_PLAYER_DIED = 8    -- a player died
M.OP_GAME_START = 9     -- host signals game has started (for late joiners)
M.OP_WORLD_STATE = 10   -- host: world_distance + background choice
M.OP_PLAYER_HIT = 11    -- host: enemy hit a player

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
M._on_presence_listeners = {}

function M.connect(config, callback)
	M.client = nakama.create_client({
		host = config.host,
		port = config.port,
		use_ssl = config.use_ssl or false,
		username = config.username or "defaultkey",
		password = config.password or "",
		engine = defold,
	})

	print("Net: connecting to " .. config.host .. ":" .. config.port)

	nakama.sync(function()
		print("Net: sync coroutine started")

		-- Authenticate with device ID
		local device_id = defold.uuid()
		print("Net: authenticating with device_id " .. device_id:sub(1, 8))

		-- Always use device-based username for auth (avoids "already in use" errors)
		-- The actual display name is set later via update_account
		local auth_username = "player_" .. device_id:sub(1, 8)
		local ok, result = pcall(nakama.authenticate_device, M.client, device_id, nil, true, auth_username)

		if not ok then
			print("Net: auth exception - " .. tostring(result))
			if callback then callback(false) end
			return
		end

		if result.error then
			-- Debug: print all result keys
			local keys = {}
			for k, v in pairs(result) do table.insert(keys, k .. "=" .. tostring(v)) end
			print("Net: auth result: " .. table.concat(keys, ", "))
			if callback then callback(false) end
			return
		end

		M.user_id = result.user_id or result.id
		local token = result.token or (result.session and result.session.token)
		if token then
			nakama.set_bearer_token(M.client, token)
		end
		print("Net: authenticated as " .. tostring(M.user_id))

		-- Create socket
		M.socket = nakama.create_socket(M.client)
		print("Net: socket created")

		M.socket.on_match_data(function(message)
			if M._on_data then
				local data_str = message.match_data.data
				local data_ok, data = pcall(json.decode, data_str)
				if data_ok then
					-- Coerce op_code to number (Nakama may send it as string)
					local op_code = tonumber(message.match_data.op_code) or 0
					local name = OP_NAMES[op_code] or tostring(op_code)
					if op_code ~= M.OP_MOVE and op_code ~= M.OP_ENEMY_STATE and op_code ~= M.OP_WORLD_STATE then
						print("Net RECV: " .. name .. " data=" .. tostring(data_str):sub(1, 120))
					end
					M._on_data(
						op_code,
						data,
						message.match_data.presence
					)
				end
			end
		end)

		M.socket.on_match_presence_event(function(message)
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
			for _, listener in ipairs(M._on_presence_listeners) do
				listener(event.joins, event.leaves)
			end
		end)

		local connect_ok = M.socket.connect()
		print("Net: socket connect returned: " .. tostring(connect_ok))
		if connect_ok then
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
		print("Net: create_room called but not connected")
		if callback then callback(false) end
		return
	end

	print("Net: creating room...")
	nakama.sync(function()
		local ok, result = pcall(M.socket.match_create)
		if not ok then
			print("Net: create room exception - " .. tostring(result))
			if callback then callback(false) end
			return
		end

		-- Try different result formats
		local match_id = nil
		if result and result.match and result.match.match_id then
			match_id = result.match.match_id
		elseif result and result.match_id then
			match_id = result.match_id
		elseif type(result) == "string" then
			match_id = result
		end

		if not match_id then
			print("Net: create room failed - no match_id in result")
			if callback then callback(false) end
			return
		end

		M.match_id = match_id
		M.is_host = true
		M.in_match = true
		M.presences = {}

		local presences = (result.match and result.match.presences) or result.presences
		if presences then
			for _, p in ipairs(presences) do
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

	print("Net: joining room " .. match_id)
	nakama.sync(function()
		local ok, result = pcall(M.socket.match_join, match_id)
		if not ok then
			print("Net: join room exception - " .. tostring(result))
			if callback then callback(false) end
			return
		end

		if result.error then
			print("Net: join room failed - " .. tostring(result.error))
			if callback then callback(false) end
			return
		end

		-- Extract match_id from result
		local joined_id = nil
		if result.match and result.match.match_id then
			joined_id = result.match.match_id
		elseif result.match_id then
			joined_id = result.match_id
		end

		if not joined_id then
			print("Net: join room failed - no match_id in result")
			if callback then callback(false) end
			return
		end

		M.match_id = joined_id
		M.is_host = false
		M.in_match = true
		M.presences = {}

		local presences = (result.match and result.match.presences) or result.presences
		if presences then
			for _, p in ipairs(presences) do
				M.presences[p.user_id] = p
			end
		end

		print("Net: joined room - " .. M.match_id)
		if callback then callback(true, M.match_id) end
	end)
end

function M.leave_room(callback)
	if not M.in_match or not M.socket or not M.match_id then
		if callback then callback() end
		return
	end

	local match_id = M.match_id
	M.match_id = nil
	M.is_host = false
	M.in_match = false
	M.presences = {}

	print("Net: leaving room " .. match_id)
	nakama.sync(function()
		pcall(M.socket.match_leave, match_id)
		print("Net: left room")
		if callback then callback() end
	end)
end

function M.list_rooms(callback)
	if not M.connected then
		if callback then callback({}) end
		return
	end

	nakama.sync(function()
		local ok, result = pcall(nakama.list_matches, M.client, 10)
		local rooms = {}
		if ok and result and result.matches then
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

-- Pending messages that failed direct send and need nakama.sync
M._send_queue = {}

function M.send(op_code, data)
	if M.socket and M.match_id then
		local payload = json.encode(data)
		local name = OP_NAMES[op_code] or tostring(op_code)
		if op_code ~= M.OP_MOVE and op_code ~= M.OP_ENEMY_STATE and op_code ~= M.OP_WORLD_STATE then
			print("Net SEND: " .. name .. " data=" .. payload:sub(1, 120))
		end
		-- Try direct send first (works if called from coroutine context)
		local ok, err = pcall(M.socket.match_data_send, M.match_id, op_code, payload)
		if not ok then
			-- Queue for flush via nakama.sync
			table.insert(M._send_queue, {
				match_id = M.match_id,
				op_code = op_code,
				payload = payload,
			})
		end
	end
end

function M.flush_sends()
	if #M._send_queue == 0 then return end
	local queue = M._send_queue
	M._send_queue = {}
	nakama.sync(function()
		for _, msg in ipairs(queue) do
			local ok, err = pcall(M.socket.match_data_send, msg.match_id, msg.op_code, msg.payload)
			if not ok then
				print("Net: send failed op=" .. tostring(msg.op_code) .. " err=" .. tostring(err))
			end
		end
	end)
end

function M.set_username(username, callback)
	if not M.client then
		if callback then callback(false, "Not connected") end
		return
	end
	nakama.sync(function()
		-- update_account(client, avatarUrl, displayName, langTag, location, timezone, username)
		local ok, result = pcall(nakama.update_account, M.client, nil, username, nil, nil, nil, username)
		if not ok then
			print("Net: set_username failed - " .. tostring(result))
			if callback then callback(false, tostring(result)) end
			return
		end
		if result and result.error then
			print("Net: set_username error - " .. tostring(result.error))
			if callback then callback(false, tostring(result.error)) end
			return
		end
		print("Net: username set to " .. username)
		if callback then callback(true) end
	end)
end

function M.list_friends(callback)
	if not M.client then
		if callback then callback({}) end
		return
	end
	nakama.sync(function()
		local ok, result = pcall(nakama.list_friends, M.client, 100)
		local friends = {}
		if ok and result and result.friends then
			for _, f in ipairs(result.friends) do
				if f.user then
					table.insert(friends, {
						user_id = f.user.id,
						username = f.user.username or f.user.display_name or "???",
						display_name = f.user.display_name or f.user.username or "???",
						state = f.state,  -- 0=mutual, 1=invite_sent, 2=invite_received, 3=blocked
						online = f.user.online or false,
					})
				end
			end
		end
		if callback then callback(friends) end
	end)
end

function M.add_friend(username, callback)
	if not M.client then
		if callback then callback(false, "Not connected") end
		return
	end
	nakama.sync(function()
		local ok, result = pcall(nakama.add_friends, M.client, nil, { username })
		if not ok then
			print("Net: add_friend failed - " .. tostring(result))
			if callback then callback(false, tostring(result)) end
			return
		end
		if result and result.error then
			print("Net: add_friend error - " .. tostring(result.error))
			if callback then callback(false, tostring(result.error)) end
			return
		end
		print("Net: friend request sent to " .. username)
		if callback then callback(true) end
	end)
end

function M.remove_friend(username, callback)
	if not M.client then
		if callback then callback(false, "Not connected") end
		return
	end
	nakama.sync(function()
		local ok, result = pcall(nakama.delete_friends, M.client, nil, { username })
		if not ok then
			if callback then callback(false, tostring(result)) end
			return
		end
		if callback then callback(true) end
	end)
end

function M.on_data(callback)
	M._on_data = callback
end

function M.on_presence(callback)
	table.insert(M._on_presence_listeners, callback)
end

function M.tick()
	M.flush_sends()
end

return M
