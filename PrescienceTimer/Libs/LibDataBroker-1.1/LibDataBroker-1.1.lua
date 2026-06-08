-- LibDataBroker-1.1
-- License: Public Domain
assert(LibStub, "LibDataBroker-1.1 requires LibStub")

local lib, oldminor = LibStub:NewLibrary("LibDataBroker-1.1", 4)
if not lib then return end
local oldminor = oldminor or 0

lib.callbacks = lib.callbacks or LibStub("CallbackHandler-1.0"):New(lib)
lib.attributestorage = lib.attributestorage or {}
lib.namestorage = lib.namestorage or {}
lib.proxystorage = lib.proxystorage or {}

if oldminor < 2 then
    local mt = {
        __index = function(self, key)
            return lib.attributestorage[self] and lib.attributestorage[self][key]
        end,
        __newindex = function(self, key, value)
            if not lib.attributestorage[self] then lib.attributestorage[self] = {} end
            lib.attributestorage[self][key] = value
            local name = lib.namestorage[self]
            if name then
                lib.callbacks:Fire("LibDataBroker_AttributeChanged", name, key, value, self)
                lib.callbacks:Fire("LibDataBroker_AttributeChanged_"..name, name, key, value, self)
                lib.callbacks:Fire("LibDataBroker_AttributeChanged_"..name.."_"..key, name, key, value, self)
                lib.callbacks:Fire("LibDataBroker_AttributeChanged__"..key, name, key, value, self)
            end
        end,
    }

    function lib:NewDataObject(name, dataobject)
        if self.proxystorage[name] then return end
        if dataobject then
            assert(type(dataobject) == "table", "Invalid dataobject: must be a table")
            self.attributestorage[dataobject] = {}
            for k, v in pairs(dataobject) do
                self.attributestorage[dataobject][k] = v
                dataobject[k] = nil
            end
        end
        dataobject = dataobject or {}
        self.proxystorage[name] = dataobject
        self.namestorage[dataobject] = name
        setmetatable(dataobject, mt)
        self.callbacks:Fire("LibDataBroker_DataObjectCreated", name, dataobject)
        return dataobject
    end
end

if oldminor < 3 then
    function lib:DataObjectIterator()
        return pairs(self.proxystorage)
    end

    function lib:GetDataObjectByName(dataobjectname)
        return self.proxystorage[dataobjectname]
    end

    function lib:GetNameByDataObject(dataobject)
        return self.namestorage[dataobject]
    end
end

if oldminor < 4 then
    local next = pairs(lib.attributestorage)
    function lib:pairs(dataobject_or_name)
        local t = type(dataobject_or_name)
        assert(t ~= "nil", "Usage: ldb:pairs(dataobject_or_name)")
        local dataobj = t == "string" and lib.proxystorage[dataobject_or_name] or dataobject_or_name
        assert(lib.attributestorage[dataobj], "Unknown dataobject")
        return next, lib.attributestorage[dataobj], nil
    end

    local ipairs_iter = ipairs({})
    function lib:ipairs(dataobject_or_name)
        local t = type(dataobject_or_name)
        assert(t ~= "nil", "Usage: ldb:ipairs(dataobject_or_name)")
        local dataobj = t == "string" and lib.proxystorage[dataobject_or_name] or dataobject_or_name
        assert(lib.attributestorage[dataobj], "Unknown dataobject")
        return ipairs_iter, lib.attributestorage[dataobj], 0
    end
end
