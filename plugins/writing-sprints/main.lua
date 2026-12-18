local ui = stwdiu.ui
local history_open, discarding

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
    local total = stwdiu.vault.stats().plain_words
    -- Vault stats count saved texts. Include edits visible in the open draft.
    local doc = stwdiu.document
    if doc and doc.kind == "text" and not doc.template_id then
        local saved = stwdiu.vault.read(doc.path)
        if saved then total = total + doc.words - saved.words end
    end
    return total
end

local function setting(key, default)
    return math.max(1, math.floor(tonumber(stwdiu.settings.get(key)) or default))
end

local function metrics(session, now, words)
    local elapsed, delta = session.elapsed, session.words
    if session.since then
        elapsed = elapsed + math.max(0, now - session.since)
        delta = delta + words - session.baseline
    end
    return elapsed, delta
end

function render_panel()
    local state, now, words = stwdiu.state, stwdiu.time.timestamp(), current_words()
    local session, rest = state.get("session"), state.get("rest")
    local log = state.get("sprints") or {}
    local goal = setting("book_word_goal", 50000)
    local duration = setting("focus_minutes", 25) * 60
    local items = {}
    if session then
        local elapsed, delta = metrics(session, now, words)
        items[1] = ui.countdown({
            duration = session.duration, seconds = session.duration - elapsed,
            running = session.since ~= nil,
            label = not session.since and "Paused" or elapsed >= session.duration and "Overtime" or "Writing",
        })
        items[2] = ui.heading(2, signed(delta) .. " words")
        if discarding then
            items[3] = ui.text("Discard this sprint?")
            items[4] = row({
                ui.button("Discard", "discard", { tone = "danger" }),
                ui.button("Cancel", "cancel", { subtle = true }),
            })
        else
            items[3] = row({
                ui.button("Finish", "finish_sprint", { icon = "check" }),
                session.since and ui.button("Pause", "pause", { icon = "pause", subtle = true })
                    or ui.button("Resume", "resume", { icon = "play", subtle = true }),
                ui.button("Discard", "ask_discard", { subtle = true }),
            })
        end
    else
        local resting = rest and rest.until_time > now
        items[1] = ui.countdown({
            duration = resting and rest.duration or duration,
            seconds = resting and rest.until_time - now or duration,
            running = resting or false, label = resting and "Break" or "Ready",
        })
        items[2] = ui.button("Start sprint", "start_sprint", { icon = "play" })
    end
    items[#items + 1] = ui.progress(words, goal, { label = number(words) .. " / " .. number(goal) .. " words" })
    if #log > 0 then
        items[#items + 1] = ui.button(history_open and "Hide history" or "History (" .. #log .. ")",
            "history", { icon = "calendar", subtle = true })
        if history_open then
            for i = #log, 1, -1 do
                local entry = log[i]
                items[#items + 1] = row({
                    ui.text(signed(entry.words) .. " words", { bold = true }),
                    ui.muted(entry.minutes .. " min · " .. entry.date),
                })
            end
        end
    end
    return ui.column(items, { gap = 14 })
end

function on_action(action)
    local state, now = stwdiu.state, stwdiu.time.timestamp()
    local session = state.get("session")
    if action == "history" then
        history_open = not history_open
    elseif action == "start_sprint" and not session then
        discarding, history_open = false, false
        state.set("rest", nil)
        state.set("session", {
            duration = setting("focus_minutes", 25) * 60,
            since = now, baseline = current_words(), elapsed = 0, words = 0,
        })
    elseif not session then
        return
    elseif action == "pause" and session.since then
        session.elapsed, session.words = metrics(session, now, current_words())
        session.since, session.baseline = nil, nil
        state.set("session", session)
    elseif action == "resume" and not session.since then
        session.since, session.baseline = now, current_words()
        state.set("session", session)
    elseif action == "finish_sprint" then
        local elapsed, words = metrics(session, now, current_words())
        local log = state.get("sprints") or {}
        log[#log + 1] = { date = stwdiu.time.datetime(), minutes = math.max(1, math.floor(elapsed / 60)), words = words }
        local long = #log % setting("rounds", 4) == 0
        local duration = 60 * (long and setting("long_break_minutes", 15) or setting("short_break_minutes", 5))
        state.set("sprints", log)
        state.set("session", nil)
        state.set("rest", { duration = duration, until_time = now + duration })
        stwdiu.app.notify("Logged " .. signed(words) .. " words.")
    elseif action == "ask_discard" then
        discarding = true
    elseif action == "cancel" then
        discarding = false
    elseif action == "discard" and discarding then
        state.set("session", nil)
        discarding = false
    end
end
