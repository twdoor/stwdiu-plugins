local ui = stwdiu.ui

local function clean(text)
    return ((text or ""):gsub("[\r\n]+", " "):match("^%s*(.-)%s*$"))
end

-- Keep source lines so a board edit leaves prose and other Markdown in place.
-- Card IDs address the current document snapshot, never a separate plugin store.
local function parse(text)
    local board = { lines = {}, columns = {}, cards = {}, newline = text:find("\r\n") and "\r\n" or "\n" }
    local lines, columns = board.lines, board.columns
    for line in (text:gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = line
    end
    local list, fence
    for i, line in ipairs(lines) do
        local marker = line:match("^%s*([~`][~`][~`]+)")
        if fence then
            if marker == fence then fence = nil end
        elseif marker then
            fence = marker
        else
            local heading = line:match("^##%s+(.+)")
            local check, title = line:match("^[-*] %[(.)%]%s+(.+)")
            if heading then
                list = { id = tostring(#columns + 1), title = clean(heading), line = i, cards = {} }
                columns[#columns + 1] = list
            elseif list and check and check:match("[ xX]") then
                local card = {
                    id = tostring(i), line = i, checked = check ~= " ", title = title, edit_text = title,
                    detail = (lines[i + 1] or ""):match("^  (%S.*)"),
                }
                list.cards[#list.cards + 1] = card
                board.cards[card.id] = card
            end
        end
    end
    return board
end

local function decorate(board)
    local paths
    for _, card in pairs(board.cards) do
        local title, tag = card.title:match("^(.-)%s+#(%S+)$")
        if tag then
            card.title, card.badge = title, tag
            card.tone = card.checked and "success" or "accent"
        end
        if card.title:find("%[%[.-%]%]") then
            if not paths then
                paths = {}
                for _, doc in ipairs(stwdiu.vault.list()) do
                    paths[doc.path], paths[doc.title] = doc.path, doc.path
                end
            end
            card.title = card.title:gsub("%[%[([^%]]+)%]%]", function(link)
                local target, alias = link:match("^([^|]+)|(.+)$")
                if not card.path then card.path = paths[target or link] end
                return alias or link
            end)
        end
    end
end

function render_board()
    local doc = stwdiu.document
    local board = parse(doc.text)
    decorate(board)
    return ui.kanban(board.columns, { id = doc.path, on_change = "change" })
end

local function insert_card(lines, list, index, task, note)
    local before = list.cards[index + 1]
    local last = list.cards[#list.cards]
    local at = before and before.line or (last and last.line + (last.detail and 2 or 1) or list.line + 1)
    table.insert(lines, at, task)
    if note then table.insert(lines, at + 1, note) end
end

function on_action(action, payload)
    local doc = stwdiu.document
    if action ~= "change" or not doc or doc.template_id ~= "official.kanban.board" then return end
    local event = stwdiu.json.decode(payload)
    local kind, title = event.kind, clean(event.title)
    local board = parse(doc.text)
    local lines, list, card = board.lines, board.columns[tonumber(event.column)], board.cards[event.card]
    if kind == "add_column" and title ~= "" then
        if lines[#lines] ~= "" then lines[#lines + 1] = "" end
        lines[#lines + 1] = "## " .. title
        lines[#lines + 1] = ""
    elseif kind == "edit_column" and list and title ~= "" then
        lines[list.line] = "## " .. title
    elseif kind == "delete_column" and list and #list.cards == 0 then
        table.remove(lines, list.line)
        if lines[list.line] == "" and (list.line == 1 or lines[list.line - 1] == "") then
            table.remove(lines, list.line)
        end
    elseif kind == "add_card" and list and title ~= "" then
        insert_card(lines, list, #list.cards, "- [ ] " .. title)
    elseif kind == "toggle_card" and card then
        lines[card.line] = lines[card.line]:gsub("%[.%]", card.checked and "[ ]" or "[x]", 1)
    elseif kind == "edit_card" and card and title ~= "" then
        local task = (card.checked and "- [x] " or "- [ ] ") .. title
        local note = clean(event.detail)
        if card.detail then table.remove(lines, card.line + 1) end
        if list then
            table.remove(lines, card.line)
            list = parse(table.concat(lines, board.newline)).columns[tonumber(event.column)]
            insert_card(lines, list, #list.cards, task, note ~= "" and "  " .. note or nil)
        else
            lines[card.line] = task
            if note ~= "" then table.insert(lines, card.line + 1, "  " .. note) end
        end
    elseif kind == "delete_card" and card then
        table.remove(lines, card.line)
        if card.detail then table.remove(lines, card.line) end
    elseif kind == "move_card" and card and list then
        local task = table.remove(lines, card.line)
        local note = card.detail and table.remove(lines, card.line)
        -- Removing a task shifts headings and card offsets, including within its own list.
        list = parse(table.concat(lines, board.newline)).columns[tonumber(event.column)]
        insert_card(lines, list, event.index, task, note)
    else
        return
    end
    stwdiu.editor.set_text(table.concat(lines, board.newline))
end
