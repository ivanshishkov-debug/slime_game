--!strict
--[[
	Signal — лёгкая замена BindableEvent для событий внутри одной стороны (сервер или клиент).
	Обработчики вызываются в отдельных потоках (task.spawn): ошибка или yield одного не мешает другим.
]]

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	Once: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
	Wait: (self: Signal<T...>) -> T...,
	DisconnectAll: (self: Signal<T...>) -> (),
}

type Handler = (...any) -> ()

type ConnectionImpl = {
	Connected: boolean,
	Disconnect: (self: ConnectionImpl) -> (),
	_handlers: { ConnectionImpl },
	_handler: Handler,
}

type SignalImpl = {
	_handlers: { ConnectionImpl },
}

local Signal = {}

local function disconnect(self: ConnectionImpl)
	if not self.Connected then
		return
	end
	self.Connected = false
	local index = table.find(self._handlers, self)
	if index then
		table.remove(self._handlers, index)
	end
end

local function connect(self: SignalImpl, handler: Handler): ConnectionImpl
	local connection: ConnectionImpl = {
		Connected = true,
		Disconnect = disconnect,
		_handlers = self._handlers,
		_handler = handler,
	}
	table.insert(self._handlers, connection)
	return connection
end

local function once(self: SignalImpl, handler: Handler): ConnectionImpl
	local connection: ConnectionImpl
	connection = connect(self, function(...)
		connection:Disconnect()
		handler(...)
	end)
	return connection
end

local function fire(self: SignalImpl, ...: any)
	-- Снимок списка: подключения/отключения во время Fire не ломают обход.
	for _, connection in table.clone(self._handlers) do
		if connection.Connected then
			task.spawn(connection._handler, ...)
		end
	end
end

local function wait(self: SignalImpl): ...any
	local thread = coroutine.running()
	once(self, function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

local function disconnectAll(self: SignalImpl)
	for _, connection in table.clone(self._handlers) do
		connection:Disconnect()
	end
end

function Signal.new<T...>(): Signal<T...>
	local self = {
		_handlers = {},
		Connect = connect,
		Once = once,
		Fire = fire,
		Wait = wait,
		DisconnectAll = disconnectAll,
	}
	return (self :: any) :: Signal<T...>
end

return Signal
