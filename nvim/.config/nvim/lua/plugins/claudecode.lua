local arrows = { ["<Left>"] = "h", ["<Down>"] = "j", ["<Up>"] = "k", ["<Right>"] = "l" }

-- Next key of a window command, or nil if cancelled. In terminal mode getcharstr() returns <C-h> as a
-- modifier-encoded key that :wincmd rejects, so <C-h> and <Left> become "h", <C-w> becomes "w", etc.
local function read_key()
	local ok, key = pcall(vim.fn.getcharstr)
	local name = ok and vim.fn.keytrans(key) or "<Esc>"
	if name == "<Esc>" or name == "<C-C>" then
		return nil
	end
	local ctrl = name:match("^<C%-(%a)>$")
	return arrows[name] or (ctrl and ctrl:lower()) or key
end

-- <C-w> in the Claude terminal, following Vim's own :terminal (:h t_CTRL-W in Vim):
--   <C-w>{cmd}  any window command, counts included
--   <C-w>N      Normal mode, to scroll or yank (unlike <Esc>, does not interrupt Claude)
--   <C-w>.      send a literal <C-w> (delete word) to Claude
local function window_command()
	local count, key = "", read_key()
	while key and key:match("^%d$") do
		count = count .. key
		key = read_key()
	end
	if key == "." then
		vim.api.nvim_chan_send(vim.bo.channel, "\23")
	elseif key == "N" then
		vim.cmd.stopinsert()
	elseif key then
		pcall(vim.cmd, count .. "wincmd " .. key)
	end
end

-- Neovim only notices a file changed on disk when it regains focus, not when you move between its
-- own windows, so Claude's edits would leave stale text on screen. Buffers with unsaved changes are
-- skipped: Neovim warns about those on :w, and a prompt here could swallow keys typed to Claude.
local function reload_visible_files()
	if not vim.tbl_contains({ "n", "nt", "t" }, vim.fn.mode(1)) then
		return
	end
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		local buf = vim.api.nvim_win_get_buf(win)
		if vim.bo[buf].buftype == "" and not vim.bo[buf].modified and vim.api.nvim_buf_get_name(buf) ~= "" then
			pcall(vim.cmd, "silent! checktime " .. buf)
		end
	end
end

return {
	"coder/claudecode.nvim",
	dependencies = { "folke/snacks.nvim" },
	config = function(_, opts)
		vim.api.nvim_create_autocmd("FileType", {
			group = vim.api.nvim_create_augroup("ClaudeCodeNav", { clear = true }),
			pattern = "claudecode",
			callback = function(ev)
				vim.keymap.set(
					"t",
					"<C-w>",
					window_command,
					{ buffer = ev.buf, nowait = true, desc = "Window command" }
				)
				vim.keymap.set("t", "<C-h>", "<C-\\><C-n><C-w>h", { buffer = ev.buf, desc = "Back to code" })
			end,
		})
		require("claudecode").setup(opts)

		vim.uv.new_timer():start(1000, 1000, vim.schedule_wrap(reload_visible_files))
	end,
	opts = {
		terminal = {
			split_side = "right",
			split_width_percentage = 0.35,
		},
	},
	-- Lets these work before any of the keys below has loaded the plugin
	cmd = {
		"ClaudeCode",
		"ClaudeCodeFocus",
		"ClaudeCodeOpen",
		"ClaudeCodeAdd",
		"ClaudeCodeSend",
		"ClaudeCodeStart",
		"ClaudeCodeStatus",
		"ClaudeCodeSelectModel",
	},
	keys = {
		{ "<leader>a", nil, desc = "AI/Claude Code" },
		{ "<leader>ac", "<cmd>ClaudeCode<cr>", desc = "Toggle Claude" },
		{ "<leader>af", "<cmd>ClaudeCodeFocus<cr>", desc = "Focus Claude" },
		-- Open, not Focus: Focus hides the window when you are already in it
		{ "<C-l>", "<cmd>ClaudeCodeOpen<cr>", desc = "Go to Claude (opens it if closed)" },
		{ "<leader>ar", "<cmd>ClaudeCode --resume<cr>", desc = "Resume Claude session" },
		{ "<leader>aC", "<cmd>ClaudeCode --continue<cr>", desc = "Continue last Claude session" },
		{ "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", desc = "Add current buffer to Claude" },
		{ "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Send selection to Claude" },
		{
			"<leader>as",
			"<cmd>ClaudeCodeTreeAdd<cr>",
			desc = "Add file from tree to Claude",
			ft = { "neo-tree", "NvimTree", "oil" },
		},
		{ "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Accept Claude diff" },
		{ "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Deny Claude diff" },
	},
}
