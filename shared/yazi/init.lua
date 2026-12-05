-- Lazygit layout: one rounded box per pane with the title in the top border,
-- the focused (current) pane green and bold, "N of M" in its bottom border,
-- no header or tab rows, and a bottom line of key hints.

local FOCUSED = ui.Style():fg("green"):bold()
local SEARCHING = ui.Style():fg("cyan"):bold()
local HINTS = "Open: <enter> | Select: <space> | Yank: y | Cut: x | Paste: p | Trash: d | Rename: r | "
	.. "New: a | Find: / | Filter: f | Hidden: . | Tasks: w | Keybindings: ~"

local function title(text, style, max)
	text = ui.truncate(text, { max = math.max(0, max), rtl = true })
	return ui.Line { ui.Span("─" .. text):style(style) }
end

local function box(area, style)
	return ui.Border(ui.Edge.ALL):area(area):type(ui.Border.ROUNDED):style(style)
end

function Root:layout()
	self._chunks = ui.Layout()
		:direction(ui.Layout.VERTICAL)
		:constraints({
			ui.Constraint.Length(0),
			ui.Constraint.Length(0),
			ui.Constraint.Fill(1),
			ui.Constraint.Length(1),
		})
		:split(self._area)
end

function Rail:redraw() return {} end -- rails stay for mouse resizing, boxes draw the edges

function Tab:build()
	local c, tab = self._chunks, self._tab
	local inner, rows = {}, {}
	for i = 1, 3 do
		local ok = c[i].w > 2 and c[i].h > 2
		inner[i] = ok and c[i]:pad(ui.Pad.xy(1)) or c[i] { w = 0 }
		rows[i] = ok and c[i]:pad(ui.Pad.y(1)) or c[i] { w = 0 }
	end

	local idle = th.mgr.border_style
	local folder = tab.current
	local filtered = folder.files.filter or tab.finder or folder.cwd.spec.is_search
	local focused = filtered and SEARCHING or FOCUSED
	local base = {}

	if inner[1].w > 0 and tab.parent then
		local cwd = tab.parent.cwd
		base[#base + 1] = box(c[1], idle):title(title(cwd.name or ya.readable_path(tostring(cwd)), idle, c[1].w - 4))
	end

	if inner[2].w > 0 then
		local b, tabs = box(c[2], focused), nil
		if #cx.tabs > 1 then -- tabs go right of the path, like lazygit's "Files - Worktrees"
			local spans = {}
			for i = 1, #cx.tabs do
				local name = ui.truncate(string.format("%d %s", i, cx.tabs[i].name), { max = 16 })
				spans[#spans + 1] = ui.Span(name):style(i == cx.tabs.idx and th.tabs.active or th.tabs.inactive)
				spans[#spans + 1] = ui.Span(i < #cx.tabs and " - " or "─"):style(focused)
			end
			tabs = ui.Line(spans):align(ui.Align.RIGHT)
		end
		local flags = Header.flags { _current = folder, _tab = tab }
		local max = c[2].w - 4 - (tabs and tabs:width() + 1 or 0)
		b = b:title(title(ya.readable_path(tostring(folder.cwd)) .. flags, focused, max))
		if tabs then
			b = b:title(tabs)
		end
		local len = #folder.files
		if len > 0 then
			local pos = string.format("%d of %d─", math.min(folder.cursor + 1, len), len)
			b = b:title(ui.Line(pos):style(focused):align(ui.Align.RIGHT), ui.Edge.BOTTOM)
		end
		base[#base + 1] = b
	end

	if inner[3].w > 0 then
		local h = folder.hovered
		base[#base + 1] = box(c[3], idle):title(title(h and ui.printable(h.name) or "", idle, c[3].w - 4))
	end

	self._base = base
	self._children = {
		Parent:new(inner[1], tab),
		Current:new(inner[2], tab),
		Preview:new(inner[3], tab),
		Rails:new(c, tab),
		Markers:new(rows, tab),
	}
end

-- Bottom line: mode (only outside normal), key hints in blue; right side: counts, size, permissions.
for _, id in ipairs { 1, 2, 3 } do
	Status:children_remove(id, Status.LEFT)
end
for _, id in ipairs { 5, 6 } do
	Status:children_remove(id, Status.RIGHT)
end

Status:children_add(function(self)
	local spans = { " " }
	if self._tab.mode.is_select or self._tab.mode.is_unset then
		spans[#spans + 1] = ui.Span(tostring(self._tab.mode):upper() .. " "):style(self:style().main)
	end
	local max = self._area.w - self:children_redraw(Status.RIGHT):width() - ui.Line(spans):width() - 2
	spans[#spans + 1] = ui.Span(ui.truncate(HINTS, { max = math.max(0, max) })):fg("blue")
	return ui.Line(spans)
end, 1000, Status.LEFT)

Status:children_add(function(self)
	local spans = {}
	local selected, yanked = #self._tab.selected, #cx.yanked
	if selected > 0 then
		spans[#spans + 1] = ui.Span(selected .. " selected  "):style(th.mgr.count_selected)
	elseif yanked > 0 then
		local cut = cx.yanked.is_cut
		spans[#spans + 1] = ui.Span(yanked .. (cut and " cut  " or " yanked  "))
			:style(cut and th.mgr.count_cut or th.mgr.count_copied)
	end
	local h = self._current.hovered
	if h and not h.cha.is_dir then
		spans[#spans + 1] = ya.readable_size(h.cha.len) .. " "
	end
	return ui.Line(spans)
end, 500, Status.RIGHT)

Status:children_add(function() return " " end, 9000, Status.RIGHT)
