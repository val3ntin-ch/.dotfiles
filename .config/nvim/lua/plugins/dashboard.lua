local header = [[
██╗   ██╗  ██╗
██║   ██║  ██║
██║   ██║  ██║
╚██╗ ██╔╝  ╚═╝
 ╚████╔╝   ██╗
  ╚═══╝    ╚═╝]]

-- Keep Git off the startup path and reuse the result when Snacks redraws.
local function git_status(dash)
  local cwd = vim.fn.getcwd()
  if dash.dashboard_cwd ~= cwd then
    dash.dashboard_cwd, dash.dashboard_git = cwd, nil
    if Snacks.git.get_root(cwd) then
      vim.system(
        { "git", "--no-optional-locks", "status", "--porcelain", "--branch" },
        { cwd = cwd, text = true, timeout = 3000 },
        vim.schedule_wrap(function(result)
          if result.code ~= 0 or dash.dashboard_cwd ~= cwd or not vim.api.nvim_buf_is_valid(dash.buf) then
            return
          end
          local lines = vim.split(result.stdout, "\n", { trimempty = true })
          local branch = lines[1]:gsub("^## ", ""):gsub("%.%.%.[^ ]+", "")
          local count = #lines - 1
          local state = count == 0 and "clean" or (count .. " changed")
          dash.dashboard_git = vim.fn.strcharpart(branch, 0, 36) .. "  ·  " .. state
          dash:update()
        end)
      )
    end
  end
  if dash.dashboard_git then
    return {
      icon = " ",
      desc = dash.dashboard_git,
      key = "G",
      action = function()
        Snacks.lazygit()
      end,
      padding = 1,
    }
  end
end

return {
  {
    "folke/snacks.nvim",
    opts = {
      dashboard = {
        preset = { header = header },
        sections = {
          function(dash)
            local compact = dash:size().height < 24 or dash:size().width < 16
            return { header = compact and "V !" or dash.opts.preset.header, padding = 1 }
          end,
          git_status,
          { section = "keys", padding = 1 },
          { section = "projects", title = "Recent projects", icon = " ", limit = 3 },
        },
      },
    },
  },
}
