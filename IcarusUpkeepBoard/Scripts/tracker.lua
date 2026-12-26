-- Keeps lists of game objects by path name instead of by reference (same approach as
-- the minimap). The game tells us when an object is created, and each use looks it up
-- again by name, so freed memory is never touched and there is no repeated FindAllOf.

local Tracker = { log = function(_) end }

local lists = {}   -- key -> { names = {path=true}, short = "ClassName", filter = fn }

local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end

local function consider(list, obj)
    local cls = obj:GetClass():GetFName():ToString()
    if list.filter and not list.filter(cls) then return end
    local path = obj:GetFullName():match("^%S+%s+(.+)$")   -- "ClassName /Path/To.Object"
    if path and not path:find("Default__", 1, true) then list.names[path] = true end
end

function Tracker.add(key, classPath, short, filter)
    local list = { names = {}, short = short, filter = filter }
    lists[key] = list
    local ok, err = pcall(NotifyOnNewObject, classPath, function(obj) pcall(consider, list, obj) end)
    if not ok then Tracker.log("cannot watch " .. classPath .. ": " .. tostring(err)) end
end

-- One full scan for objects that already existed. Once per world, not per refresh.
function Tracker.seed(key)
    local list = lists[key]
    for _, obj in ipairs(FindAllOf(list.short) or {}) do
        if valid(obj) then pcall(consider, list, obj) end
    end
end

-- Calls fn(obj) for every tracked object that still exists; forgets the others.
-- Two passes, so the list is never changed while it is being walked.
function Tracker.each(key, fn)
    local paths = {}
    for path in pairs(lists[key].names) do paths[#paths + 1] = path end
    for _, path in ipairs(paths) do
        local obj = StaticFindObject(path)
        if valid(obj) then fn(obj) else lists[key].names[path] = nil end
    end
end

return Tracker
