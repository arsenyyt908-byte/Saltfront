-- Saltfront 0.1.0 | VISE Luau | story mode, GTA VI 1.0.2.1
-- F6: squall / F7: cyclone / F8: 60 s preview / F9: release overrides
local FLASHES = true
local LAMPS = true
local HEIGHT_SCALE = 1.0 -- 0..1, global water offset
local function log(s) vise.log("[Saltfront] "..s) end
local failures = {}
local function attempt(name, sig, ...)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if not ok and not failures[name] then
        failures[name] = true
        log(name.." failed: "..tostring(a))
    end
    return ok, a, b, c
end
local function read(name, sig, ...)
    local ok, a, b, c = attempt(name, sig, ...)
    if ok then return a, b, c end
    return nil
end

-- time in seconds, weather, wind, wave scale, puddles, surge, grid loss, flash interval
local squall = {
    {0, "base", 2, 2, 0, 0, 0, 0},
    {24, "clouds", 6, 4, 0.08, 0, 0, 0},
    {48, "rain", 12, 6, 0.62, 0.25, 0, 0},
    {74, "thunder", 19, 9, 1, 1.15, 0.35, 8},
    {102, "thunder", 17, 8, 1, 1.65, 0.54, 12},
    {126, "rain", 10, 6, 0.88, 1.35, 0.32, 0},
    {152, "clouds", 5, 3, 0.60, 0.40, 0.08, 0},
    {180, "base", 2, 2, 0, 0, 0, 0},
}
local cyclone = {
    {0, "base", 2, 2, 0, 0, 0, 0},
    {24, "clouds", 8, 5, 0.12, 0, 0, 0},
    {48, "rain", 14, 7, 0.75, 0.32, 0, 0},
    {72, "thunder", 20, 9, 1, 1.25, 0.28, 9},
    {98, "hurricane", 25, 11, 1, 2.45, 0.64, 7},
    {120, "thunder", 18, 9, 1, 2.9, 0.55, 11},
    {141, "clouds", 5, 4, 0.9, 2.72, 0.38, 0},
    {155, "clouds", 5, 4, 0.86, 2.5, 0.35, 0},
    {172, "thunder", 19, 8, 1, 2.75, 0.52, 8},
    {194, "hurricane", 27, 12, 1, 3.4, 0.78, 6},
    {214, "thunder", 21, 10, 1, 3.8, 0.70, 9},
    {243, "rain", 10, 6, 1, 2.65, 0.45, 0},
    {270, "clouds", 6, 4, 0.82, 0.95, 0.17, 0},
    {300, "base", 2, 2, 0, 0, 0, 0},
}

local models = {}
for suffix in string.gmatch("01a 01b 02a 02b 03a 04a 04b 05a 06a 07a 08a 11a 12a 12b 13a 13b 14a 14b 15a 16a 18a 25a 27a 28a 31a 32b 34a 40a 43a 47a", "%S+") do
    table.insert(models, string.upper(vise.mm3_64("prop_am_streetlight_"..suffix)))
end
local function exists(h)
    return vise.native.handle_valid(h) and read("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end
local function coords(h)
    return read("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
end
local function sameLamp(h, model)
    if not vise.native.handle_valid(h) then return false end
    local valid = read("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    if valid ~= true then return valid end
    local got = read("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
    if got == nil then return nil end
    return string.upper(got) == model
end
local function lit(h)
    return read("ENTITY::_GET_ARE_ANY_ENTITY_LIGHTS_ON", "h->b", h)
end
local function switch(h, value)
    return attempt("ENTITY::SET_ENTITY_LIGHTS", "h,b->", h, value)
end
-- World-space breaker cells. Within each cell some poles stay powered.
local function breaker(x, y)
    local a,b = math.floor(x/95),math.floor(y/95)
    local circuit = (a*37 + b*71 + a*b*13) % 101 / 101
    local pole = (math.floor(x/4)*19 + math.floor(y/4)*41) % 97 / 97
    if pole > 0.87 then return 2 end
    return 0.07 + 0.53*circuit + 0.22*pole
end
local offsets = {{0,0},{36,0},{-36,0},{0,36},{0,-36},{28,28},{-28,28},{28,-28},{-28,-28}}
local function scan(s, x, y, z)
    if s.count >= 40 then return end
    local model = models[s.cursor]
    local delta = offsets[s.probe]
    s.cursor = s.cursor % #models + 1
    if s.cursor == 1 then s.probe = s.probe % #offsets + 1 end
    local h = read("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h",
        x+delta[1], y+delta[2], z, 55, model, 0, false)
    if not h or s.lamps[h] or s.unsupported[h] or not sameLamp(h,model) then return end
    local lx,ly = coords(h)
    if not lx then return end
    local trip = breaker(lx,ly)
    if s.loss < trip or lit(h) ~= true then return end
    -- Only touch initially lit fixtures. Verify polarity on the following updates.
    local want = s.off ~= false
    if switch(h, want) then
        s.lamps[h] = {model=model, x=lx, y=ly, trip=trip, flag=want, check=s.real+0.25, tries=1}
        s.count += 1
    end
end
local function service(s, x, y, closing)
    for h, p in pairs(s.lamps) do
        local same = sameLamp(h,p.model)
        local remove = same == false
        if same then
            local release = closing or s.loss < p.trip-0.04 or (p.x-x)^2+(p.y-y)^2 > 135^2
            if release then
                remove = lit(h) == true or switch(h, not p.flag)
            elseif p.check and s.real >= p.check then
                local on = lit(h)
                if on == false then
                    s.off = p.flag
                    s.confirmed += 1
                    p.check = nil
                elseif on == true and p.tries == 1 and s.off ~= p.flag then
                    if switch(h, not p.flag) then
                        p.flag = not p.flag
                        p.tries = 2
                        p.check = s.real + 0.25
                    end
                else
                    -- Never force an unresponsive fixture dark while discarding its handle.
                    if on == true then
                        remove = true
                    else
                        remove = switch(h, not p.flag)
                    end
                    s.unsupported[h] = true
                end
            end
        end
        if remove then
            s.lamps[h] = nil
            s.count -= 1
        end
    end
end

local active = nil
local cancel = false
local function capture()
    local a,b,t = buffer.create(8),buffer.create(8),buffer.create(8)
    local ok = attempt("MISC::GET_CURR_WEATHER_STATE", "buf,buf,buf->", a,b,t)
    if ok then
        local prev,nextId,blend = buffer.readu32(a,0),buffer.readu32(b,0),buffer.readf32(t,0)
        if prev > 0 and nextId > 0 and blend >= 0 and blend <= 1 then
            return prev,nextId,blend
        end
    end
    local w = read("MISC::GET_PREV_WEATHER_TYPE_HASH_NAME", "->u32")
    if w and w > 0 then return w,w,0 end
    return nil
end
local function begin(seq, speed, title)
    if read("MISC::_IS_WEATHER_TYPE_OVERRIDDEN","->b") or read("MISC::_GET_WEATHER_TYPE_FROZEN","->b") then
        log("Weather controlled elsewhere. Skipped.")
        return
    end
    local ped = read("PLAYER::PLAYER_PED_ID", "->h")
    if not ped or not exists(ped) then log("Player unavailable"); return end
    local a,b,t = capture()
    if not a then log("Cannot save weather. Skipped."); return end
    local wind = math.clamp(read("MISC::GET_WIND_SPEED","->f32") or 2,0,27)
    local wet = math.clamp(read("MISC::_GET_RAIN_PUDDLE_LEVEL","->f32") or 0,0,1)
    local base = if t < 0.5 then a else b
    local keys = {}
    for i,k in ipairs(seq) do
        keys[i] = if k[2] == "base" then base else vise.joaat(k[2])
    end
    active = {seq=seq, keys=keys, speed=speed, a=a,b=b,blend=t, wind=wind, wet=wet,
        time=0,real=0,stage=0,update=0,probe=1,cursor=1,loss=0,lightsAt=0,searchAt=0,
        lamps={},unsupported={},count=0,confirmed=0,flashAt=0,dirty={},cleanup=0}
    log(title.." started")
end
local function setWeather(a,b,t,frozen)
    return attempt("MISC::SET_CURR_WEATHER_STATE","u32,u32,f32,b->",a,b,t,frozen)
end
local function water(height)
    return attempt("WATER::_SET_GLOBAL_WATER_HEIGHT_OFFSET","f32->",height)
end
local function waves(level,fast)
    return attempt("WATER::_OVERRIDE_OCEAN_BEAUFORT_SCALE","i32,b->",level,fast)
end
local function wind(speed)
    return attempt("MISC::SET_WIND_SPEED","f32->",speed)
end
local function reset(s)
    local d = s.dirty
    if d.height and water(0) then d.height = nil end
    if d.wave and waves(-1,false) then d.wave = nil end
    if d.wind and wind(-1) then d.wind = nil end
    if d.wet and attempt("MISC::_CLEAR_PUDDLE_LEVEL_OVERRIDE","->") then d.wet = nil end
    if d.weather and setWeather(s.a,s.b,s.blend,false) then d.weather = nil end
    service(s,0,0,true)
    s.cleanup += 1
    if not next(d) and s.count == 0 then
        log("Restored. Verified lamp outages: "..s.confirmed)
        active = nil
    elseif s.cleanup == 3 then
        log("Reset incomplete, retrying. Lamp handles: "..s.count)
    end
end
local function advance(s)
    local seq = s.seq
    local i = math.max(1,s.stage)
    while i < #seq and s.time >= seq[i+1][1] do i += 1 end
    if i == #seq then reset(s); return end
    local a,b = seq[i],seq[i+1]
    if s.stage ~= i then
        s.stage = i
        log(string.format("Phase %d: %s -> %s", i,a[2],b[2]))
    end
    local f = math.clamp((s.time-a[1])/(b[1]-a[1]),0,1)
    local t = f*f*(3-2*f)
    local function mix(n, original)
        local v = if original and i == 1 then original else a[n]
        local w = if original and i+1 == #seq then original else b[n]
        return v+(w-v)*t
    end
    local d=s.dirty
    -- Resolve a natural blend to the nearer weather before bringing in the front.
    -- Reconstruct the captured blend at the tail without a visible cut.
    local from,to,ratio = s.keys[i],s.keys[i+1],t
    local function ease(u) return u*u*(3-2*u) end
    local near = if s.blend < 0.5 then 0 else 1
    if i == 1 then
        if f < 0.18 then
            from,to,ratio=s.a,s.b,s.blend+(near-s.blend)*ease(f/0.18)
        else
            ratio=ease((f-0.18)/0.82)
        end
    elseif i == #seq-1 then
        if f > 0.82 then
            from,to,ratio=s.a,s.b,near+(s.blend-near)*ease((f-0.82)/0.18)
        else
            ratio=ease(f/0.82)
        end
    end
    if not setWeather(from,to,ratio,true) then reset(s); return end
    d.weather=true
    if wind(mix(3,s.wind)) then d.wind=true end
    if attempt("MISC::_SET_PUDDLE_LEVEL_OVERRIDE","f32->",mix(5,s.wet)) then d.wet=true end
    local wave = math.floor(mix(4)+0.5)
    if s.wave ~= wave and waves(wave,true) then s.wave=wave; d.wave=true end
    local height = math.clamp(mix(6)*HEIGHT_SCALE,0,3.8)
    if height>0 and water(height) then d.height=true end
    s.loss=mix(7)
    local gap = if t < 0.5 then a[8] else b[8]
    if FLASHES and gap > 0 and s.real >= s.flashAt then
        attempt("MISC::FORCE_LIGHTNING_FLASH","->")
        s.flashAt = s.real + math.max(5,gap/s.speed) + math.random()*2
    end
end

local function tick(dt)
    local stop = cancel or vise.input.just_pressed("F9")
    cancel=false
    if not vise.native.available() then
        if active then active.stopping=true end
        return
    end
    if active and (stop or active.stopping or active.cleanup>0) then
        active.retryIn = (active.retryIn or 0)-dt
        if stop or active.retryIn<=0 then
            active.retryIn=0.25
            reset(active)
        end
        return
    end
    if stop then return end
    if not active then
        if vise.input.just_pressed("F6") then begin(squall,1,"Squall")
        elseif vise.input.just_pressed("F7") then begin(cyclone,1,"Cyclone")
        elseif vise.input.just_pressed("F8") then begin(cyclone,5,"Preview") end
    end
    local s = active
    if not s then return end
    local delta = math.clamp(dt,0,0.25)
    s.real += delta
    s.time += delta*s.speed
    if s.real >= s.update then
        s.update=s.real+0.05
        if read("DLC::GET_IS_LOADING_SCREEN_ACTIVE","->b") then reset(s); return end
        advance(s)
        if not active or s.cleanup>0 then return end
    end
    if not LAMPS or (s.loss < 0.07 and s.count == 0) then return end
    if s.real >= s.searchAt then
        s.searchAt = s.real+0.03
        local ped = read("PLAYER::PLAYER_PED_ID","->h")
        if not ped or not exists(ped) then return end
        local x,y,z = coords(ped)
        if not x then return end
        if s.real >= s.lightsAt then
            s.lightsAt = s.real+0.30
            service(s,x,y,false)
        end
        if s.loss >= 0.07 then scan(s,x,y,z) end
    end
end
vise.on_tick(function(dt)
    local ok,err=pcall(tick,dt)
    if not ok then
        if active then active.stopping=true end
        if not failures.tick then failures.tick=true; log("Tick error: "..tostring(err)) end
    end
end)
if vise.events and vise.events.on then
    vise.events.on("vise.mods.restore_all",function() cancel=true end)
end
if vise.on_unload then
    vise.on_unload(function(reason)
        if active and reason ~= "shutdown" and vise.native.available() then reset(active) end
    end)
end
log("0.1.0 ready | F6 squall | F7 cyclone | F8 preview | F9 reset")
