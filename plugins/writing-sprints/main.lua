-- Official Stwdiu Writing Sprints plugin (powered by ely-project PomodoroTimer)

local function current_words()
    local stats = stwdiu.vault.stats()
    return tonumber(stats and stats.total_words) or 0
end

local function load_log()
    local data = stwdiu.state.get("sprints")
    if type(data) ~= "table" then
        return {}
    end
    return data
end

local function timer_config()
    local preset = stwdiu.state.get("preset")
    if preset == "15" then
        return 15, 3, 10, 4
    elseif preset == "50" then
        return 50, 10, 25, 3
    end
    local focus = tonumber(stwdiu.settings.get("focus_minutes")) or 25
    local short_b = tonumber(stwdiu.settings.get("short_break_minutes")) or 5
    local long_b = tonumber(stwdiu.settings.get("long_break_minutes")) or 15
    local rounds = tonumber(stwdiu.settings.get("rounds")) or 4
    return focus, short_b, long_b, rounds
end

function toggle_panel()
    stwdiu.app.open_view("timer")
end

function open_tracker()
    stwdiu.app.open_view("tracker")
end

local function build_sprint_controls(compact)
    local ui = stwdiu.ui
    local now_words = current_words()
    local active = stwdiu.state.get("active_sprint")
    local focus, short_b, long_b, rounds = timer_config()
    local preset = stwdiu.state.get("preset") or "default"

    local children = {
        ui.tabs(preset, {
            { id = "default", label = "Default" },
            { id = "15", label = "15 / 3" },
            { id = "50", label = "50 / 10" },
        }, "select_preset"),
        ui.pomodoro({
            id = "sprint-timer-" .. preset,
            focus = focus,
            short_break = short_b,
            long_break = long_b,
            rounds = rounds,
            on_phase = "phase_changed",
        }),
    }

    if type(active) == "table" then
        local delta = now_words - (tonumber(active.start_words) or now_words)
        local elapsed_min = math.max(1, math.floor((stwdiu.time.timestamp() - (tonumber(active.started_at) or stwdiu.time.timestamp())) / 60))
        local wpm = delta > 0 and math.floor(delta / elapsed_min) or 0
        children[#children + 1] = ui.card({
            title = "Active sprint",
            subtitle = "Started at " .. tostring(active.started_label or ""),
            tone = "accent",
        }, {
            ui.grid(2, {
                ui.stat("Words written", (delta >= 0 and "+" or "") .. tostring(delta), { tone = delta > 0 and "success" or "neutral" }),
                ui.stat("Pace", tostring(wpm) .. " wpm", { detail = tostring(elapsed_min) .. " min" }),
            }),
            ui.row({
                ui.button("Finish & log", "finish_sprint", { icon = "check", tone = "accent" }),
                ui.button("Discard", "discard_sprint", { subtle = true }),
            }, { wrap = true, gap = 8 }),
        })
    else
        children[#children + 1] = ui.row({
            ui.button("Track sprint words", "start_sprint", { icon = "pen-line", tone = "accent" }),
        })
    end

    if not compact then
        local goal = tonumber(stwdiu.settings.get("book_word_goal")) or 50000
        local remaining = math.max(0, goal - now_words)
        local log = load_log()
        local total_logged = 0
        for _, entry in ipairs(log) do
            total_logged = total_logged + math.max(0, tonumber(entry.words) or 0)
        end

        children[#children + 1] = ui.card({
            title = "Vault word goal",
            subtitle = tostring(remaining) .. " words remaining to " .. tostring(goal),
        }, {
            ui.progress(now_words, goal, {
                label = tostring(now_words) .. " / " .. tostring(goal) .. " words",
                tone = now_words >= goal and "success" or "accent",
            }),
            ui.grid(3, {
                ui.stat("Vault words", tostring(now_words)),
                ui.stat("Sprints logged", tostring(#log)),
                ui.stat("Sprint words", tostring(total_logged), { tone = "accent" }),
            }),
        })

        if #log > 0 then
            local rows = {}
            for i = #log, math.max(1, #log - 14), -1 do
                local item = log[i]
                rows[#rows + 1] = {
                    tostring(item.date or ""),
                    tostring(item.minutes or 0) .. " min",
                    "+" .. tostring(item.words or 0),
                    tostring(item.wpm or 0) .. " wpm",
                }
            end
            children[#children + 1] = ui.card({
                title = "Recent sprints",
                subtitle = "Saved per vault",
            }, {
                ui.table({ "When", "Duration", "Words", "Pace" }, rows),
                ui.row({
                    ui.button("Clear history", "clear_history", {
                        icon = "trash",
                        tone = "danger",
                        subtle = true,
                    }),
                }),
            })
        end
    end

    return ui.column(children, { gap = 12 })
end

function render_panel()
    return build_sprint_controls(true)
end

function render_page()
    return build_sprint_controls(false)
end

function on_action(action, payload)
    if action == "select_preset" and type(payload) == "string" then
        stwdiu.state.set("preset", payload)
        return
    end

    if action == "start_sprint" then
        stwdiu.state.set("active_sprint", {
            start_words = current_words(),
            started_at = stwdiu.time.timestamp(),
            started_label = stwdiu.time.time(),
        })
        stwdiu.app.notify("Tracking sprint words")
        return
    end

    if action == "discard_sprint" then
        stwdiu.state.set("active_sprint", nil)
        return
    end

    if action == "finish_sprint" then
        local active = stwdiu.state.get("active_sprint")
        if type(active) ~= "table" then
            return
        end
        local delta = math.max(0, current_words() - (tonumber(active.start_words) or 0))
        local minutes = math.max(1, math.floor((stwdiu.time.timestamp() - (tonumber(active.started_at) or stwdiu.time.timestamp())) / 60))
        local wpm = math.floor(delta / minutes)
        local log = load_log()
        log[#log + 1] = {
            date = stwdiu.time.datetime(),
            minutes = minutes,
            words = delta,
            wpm = wpm,
        }
        stwdiu.state.set("sprints", log)
        stwdiu.state.set("active_sprint", nil)
        stwdiu.app.notify("Logged sprint: +" .. tostring(delta) .. " words (" .. tostring(wpm) .. " wpm)")
        return
    end

    if action == "phase_changed" and type(payload) == "string" then
        if payload == "short-break" or payload == "long-break" then
            stwdiu.app.notify("Sprint complete — time for a break")
        elseif payload == "focus" then
            stwdiu.app.notify("Break over — back to writing")
        end
        return
    end

    if action == "clear_history" then
        stwdiu.state.set("sprints", {})
        stwdiu.app.notify("Cleared sprint history")
        return
    end
end
