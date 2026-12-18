local ui = stwdiu.ui
local confirmation
local page = 1
local PAGE_SIZE = 8

local function row(children)
    return ui.row(children, { wrap = true, gap = 8 })
end

local function number(n)
    local digits = string.format("%.0f", math.abs(n))
    local grouped = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (n < 0 and "-" or "") .. grouped
end

local function signed(n)
    return (n > 0 and "+" or "") .. number(n)
end

local function current_words()
    local total = stwdiu.vault.stats().total_words
    -- Vault stats count saved texts. Include edits visible in the open draft.
    local doc = stwdiu.document
    if doc and doc.kind == "text" then
        local saved = stwdiu.vault.read(doc.path)
        if saved then total = total + doc.words - saved.words end
    end
    return total
end

local function setting(key, default)
    return math.max(1, math.floor(tonumber(stwdiu.settings.get(key)) or default))
end

local function timer(compact)
    local preset = stwdiu.state.get("preset") or "default"
    local custom = setting("focus_minutes", 25)
    local focus, short, long, rounds
    if preset == "15" then
        focus, short, long, rounds = 15, 3, 10, 4
    elseif preset == "50" then
        focus, short, long, rounds = 50, 10, 25, 3
    else
        focus, short, long, rounds = custom, setting("short_break_minutes", 5),
            setting("long_break_minutes", 15), setting("rounds", 4)
    end
    local label = (custom == 15 or custom == 50) and "Custom" or (custom .. " min")
    local children = {
        ui.tabs(preset, {
            { id = "15", label = "15 min" },
            { id = "default", label = label },
            { id = "50", label = "50 min" },
        }, "select_preset"),
        ui.pomodoro({
            id = "sprint-timer-" .. preset,
            focus = focus, short_break = short, long_break = long, rounds = rounds,
            on_phase = "phase_changed",
        }),
        ui.muted(short .. " min breaks · " .. long .. " min after " .. rounds .. (rounds == 1 and " round" or " rounds")),
    }
    if compact then return ui.column(children) end
    return ui.card({ title = "Focus timer", icon = "clock" }, children)
end

local function metrics(active, words)
    local delta = words - active.start_words
    local elapsed = math.max(1, stwdiu.time.timestamp() - active.started_at)
    local minutes = math.floor(elapsed / 60)
    local pace = math.floor(math.max(0, delta) * 60 / math.max(60, elapsed))
    return delta, minutes, pace
end

local function confirm(message, label, action)
    return ui.column({
        ui.text(message, { bold = true }),
        row({
            ui.button(label, action, { tone = "danger", icon = "trash" }),
            ui.button("Cancel", "cancel", { subtle = true }),
        }),
    })
end

local function counter(words, compact)
    local active = stwdiu.state.get("active_sprint")
    if not active then
        return ui.card({ title = "Word counter", icon = "pen", tone = "accent" }, {
            ui.muted("Track changes across vault texts independently of the timer."),
            row({ ui.button("Track words", "start_sprint", { icon = "pen" }) }),
        })
    end

    local delta, minutes, pace = metrics(active, words)
    if compact and confirmation == "discard" then
        return confirm("Discard this session (" .. signed(delta) .. " words)?", "Discard", "discard_sprint")
    end
    local children = {}
    if compact then
        children[1] = row({
            ui.heading(2, signed(delta) .. " words"), ui.muted(pace .. " wpm"),
        })
    else
        children[1] = ui.grid(2, {
            ui.stat("Net words", signed(delta)),
            ui.stat("Words per minute", number(pace)),
        })
    end
    if confirmation == "discard" then
        children[2] = confirm("Discard this session?", "Discard", "discard_sprint")
    else
        children[2] = row({
            ui.button("Finish & log", "finish_sprint", { icon = "check" }),
            ui.button("Discard", "ask_discard", { subtle = true }),
        })
    end
    return ui.card({
        title = "Tracking words", icon = "pen", tone = "accent",
        subtitle = "Since " .. active.started_label .. " · " .. (minutes == 0 and "under 1 min" or minutes .. " min"),
    }, children)
end

local function goal_card(words)
    local goal = setting("book_word_goal", 50000)
    local remaining = goal - words
    return ui.card({
        title = "Vault word goal", icon = "target",
        subtitle = remaining > 0 and (number(remaining) .. " words to go") or "Goal reached",
        tone = remaining > 0 and "neutral" or "success",
    }, {
        ui.progress(words, goal, { label = number(words) .. " / " .. number(goal) .. " words" }),
    })
end

local function history()
    local log = stwdiu.state.get("sprints") or {}
    if #log == 0 then
        return ui.card({ title = "Sprint history", icon = "calendar" }, {
            ui.muted("Choose Track words, then Finish & log to save your first session here."),
        })
    end
    local today, today_words, total, minutes = stwdiu.time.date(), 0, 0, 0
    for _, entry in ipairs(log) do
        if entry.date:sub(1, 10) == today then today_words = today_words + entry.words end
        total = total + entry.words
        minutes = minutes + entry.minutes
    end
    local pages = math.ceil(#log / PAGE_SIZE)
    local last = #log - (page - 1) * PAGE_SIZE
    local rows = {}
    for i = last, math.max(1, last - PAGE_SIZE + 1), -1 do
        local entry = log[i]
        local when = entry.date
        if when:sub(1, 10) == today then when = "Today " .. when:sub(12) end
        rows[#rows + 1] = { when, entry.minutes .. " min", signed(entry.words), number(entry.wpm) }
    end
    local children = {
        ui.grid(3, {
            ui.stat("Words today", signed(today_words)),
            ui.stat("Total words logged", signed(total)),
            ui.stat("Minutes tracked", number(minutes)),
        }),
        ui.table({ "When", "Duration", "Words", "WPM" }, rows),
    }
    if confirmation == "clear" then
        children[#children + 1] = confirm("Clear all sprint history in this vault?", "Clear history", "clear_history")
    else
        local actions = {}
        if pages > 1 then
            actions[1] = ui.muted("Page " .. page .. " of " .. pages)
            if page > 1 then actions[#actions + 1] = ui.button("Newer", "newer") end
            if page < pages then actions[#actions + 1] = ui.button("Older", "older") end
        end
        actions[#actions + 1] = ui.button("Clear history", "ask_clear", { icon = "trash", subtle = true })
        children[#children + 1] = row(actions)
    end
    return ui.card({
        title = "Sprint history", icon = "calendar",
        badge = #log .. (#log == 1 and " session" or " sessions"),
    }, children)
end

function toggle_panel()
    stwdiu.app.open_view("timer")
end

function open_tracker()
    stwdiu.app.open_view("tracker")
end

function render_panel()
    return ui.column({ timer(true), counter(current_words(), true) }, { gap = 14 })
end

function render_page()
    local words = current_words()
    return ui.column({
        ui.grid(2, {
            timer(false),
            ui.column({ counter(words, false), goal_card(words) }, { gap = 16 }),
        }, { gap = 16 }),
        history(),
    }, { gap = 16 })
end

function on_action(action, payload)
    local state = stwdiu.state
    if action == "select_preset" then
        state.set("preset", payload)
    elseif action == "start_sprint" and not state.get("active_sprint") then
        confirmation = nil
        state.set("active_sprint", {
            start_words = current_words(),
            started_at = stwdiu.time.timestamp(),
            started_label = stwdiu.time.time(),
        })
    elseif action == "finish_sprint" then
        local active = state.get("active_sprint")
        if not active then return end
        local delta, minutes, pace = metrics(active, current_words())
        minutes = math.max(1, minutes)
        local log = state.get("sprints") or {}
        log[#log + 1] = { date = stwdiu.time.datetime(), minutes = minutes, words = delta, wpm = pace }
        state.set("sprints", log)
        state.set("active_sprint", nil)
        confirmation, page = nil, 1
        stwdiu.app.notify("Logged " .. signed(delta) .. " words in " .. minutes .. " min.")
    elseif action == "ask_discard" then
        confirmation = "discard"
    elseif action == "ask_clear" then
        confirmation = "clear"
    elseif action == "cancel" then
        confirmation = nil
    elseif action == "discard_sprint" and confirmation == "discard" then
        state.set("active_sprint", nil)
        confirmation = nil
    elseif action == "clear_history" and confirmation == "clear" then
        state.set("sprints", nil)
        confirmation, page = nil, 1
    elseif action == "older" then
        page = math.min(page + 1, math.ceil(#state.get("sprints") / PAGE_SIZE))
    elseif action == "newer" then
        page = math.max(1, page - 1)
    elseif action == "phase_changed" then
        -- The native widget emits the same event for skipped and completed phases.
        if payload == "short-break" or payload == "long-break" then
            stwdiu.app.notify(state.get("active_sprint") and "Break time. Finish & log when you're ready." or "Break time.")
        elseif payload == "focus" then
            stwdiu.app.notify("Ready for the next focus round.")
        end
    end
end
