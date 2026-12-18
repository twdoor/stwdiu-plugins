-- Worldbuilding Pack: live lore callout block & quick-insert command

local VALID_TONES = {
    accent = true,
    success = true,
    warning = true,
    danger = true,
    muted = true,
    neutral = true,
}

function insert_callout()
    stwdiu.editor.insert("\n```callout\naccent | Lore Note\nWrite a worldbuilding reminder, myth, or continuity note here.\n```\n")
    stwdiu.app.notify("Inserted lore callout block")
end

-- Syntax inside ```callout:
--   warning | Continuity Check
--   The harbour bridge collapsed two winters before Chapter 1.
function render_callout_block(source)
    local ui = stwdiu.ui
    local lines = {}
    for line in (source .. "\n"):gmatch("(.-)\n") do
        table.insert(lines, line)
    end
    while #lines > 0 and stwdiu.text.trim(lines[1]) == "" do
        table.remove(lines, 1)
    end
    while #lines > 0 and stwdiu.text.trim(lines[#lines]) == "" do
        table.remove(lines)
    end
    if #lines == 0 then
        return ui.callout("Add a header like `accent | Lore Note` followed by your note.", {
            title = "Empty Callout",
            tone = "muted",
        })
    end

    local tone = "accent"
    local title = "Lore Note"
    local body_start = 1

    local first = stwdiu.text.trim(lines[1])
    local left, right = first:match("^(.-)|(.*)$")
    if left and right then
        local maybe_tone = string.lower(stwdiu.text.trim(left))
        local maybe_title = stwdiu.text.trim(right)
        if VALID_TONES[maybe_tone] then
            tone = maybe_tone
            title = maybe_title ~= "" and maybe_title or "Note"
            body_start = 2
        else
            title = stwdiu.text.trim(left)
            if maybe_title ~= "" then
                lines[1] = maybe_title
                body_start = 1
            else
                body_start = 2
            end
        end
    end

    local body_lines = {}
    for i = body_start, #lines do
        table.insert(body_lines, lines[i])
    end
    local body = stwdiu.text.trim(table.concat(body_lines, "\n"))
    if body == "" then
        body = title
        title = nil
    end

    return ui.callout(body, {
        title = title,
        tone = tone,
    })
end
