-- luacheck: globals io.popen
local health = require('biscuit.health')

describe('biscuit.health', function()
  local originals
  local reports
  local version
  local executable
  local limit
  local clients
  local tracked

  before_each(function()
    originals = {
      health = vim.health,
      version = vim.version,
      executable = vim.fn.executable,
      popen = io.popen,
      get_clients = vim.lsp.get_clients,
      tracked_count = require('biscuit.loader').tracked_count,
    }
    reports = {}
    vim.health = {}
    for _, level in ipairs({ 'start', 'ok', 'info', 'warn', 'error' }) do
      vim.health[level] = function(message, advice)
        table.insert(reports, { level, message, advice })
      end
    end
    version = { major = 0, minor = 10, patch = 0 }
    executable = 1
    limit = '1024'
    clients = {}
    tracked = 0
    vim.version = function()
      return version
    end
    vim.fn.executable = function(command)
      assert.equals('fd', command)
      return executable
    end
    io.popen = function()
      return {
        read = function()
          return limit
        end,
        close = function() end,
      }
    end
    vim.lsp.get_clients = function(opts)
      assert.same({ bufnr = 0 }, opts)
      return clients
    end
    require('biscuit.loader').tracked_count = function()
      return tracked
    end
    require('biscuit').setup({ codes = { 'any', 'slicescontains' } })
  end)

  after_each(function()
    vim.health = originals.health
    vim.version = originals.version
    vim.fn.executable = originals.executable
    io.popen = originals.popen
    vim.lsp.get_clients = originals.get_clients
    require('biscuit.loader').tracked_count = originals.tracked_count
    require('biscuit').setup()
  end)

  local function has_report(level, message)
    for _, report in ipairs(reports) do
      if report[1] == level and report[2] == message then
        return true
      end
    end
    return false
  end

  it('reports supported Neovim, fd, descriptor limit and configured codes', function()
    health.check()
    assert.is_true(has_report('start', 'biscuit.nvim'))
    assert.is_true(has_report('ok', 'Neovim version: 0.10.0'))
    assert.is_true(has_report('ok', 'fd found (fast file search)'))
    assert.is_true(has_report('ok', 'File descriptor limit: 1024'))
    assert.is_true(has_report('ok', 'Diagnostic codes configured: 2'))
    assert.is_true(has_report('info', '  any, slicescontains'))
    assert.is_true(has_report('info', 'No LSP clients attached to current buffer'))
  end)

  it('rejects unsupported Neovim and warns about missing fd and low limits', function()
    version.minor = 9
    executable = 0
    limit = '256'
    health.check()
    assert.is_true(has_report('error', 'Neovim >= 0.10.0 required'))
    assert.is_true(has_report('warn', 'fd not found'))
    assert.is_true(has_report('warn', 'File descriptor limit is low (256)'))
    assert.is_false(has_report('ok', 'File descriptor limit: 256'))
  end)

  it('accepts future major Neovim releases and reports active clients and buffers', function()
    version = { major = 1, minor = 0, patch = 0 }
    clients = { { name = 'gopls' }, { name = 'lua_ls' } }
    tracked = 3
    require('biscuit').setup({ auto_close = false, batch_size = 5, batch_delay = 25, wave_delay = 1000 })
    health.check()
    assert.is_true(has_report('ok', 'Neovim version: 1.0.0'))
    assert.is_true(has_report('ok', 'LSP clients active: gopls, lua_ls'))
    assert.is_true(has_report('info', 'Tracked buffers: 3'))
    assert.is_true(has_report('info', 'Batch size: 5, batch delay: 25ms'))
    assert.is_true(has_report('info', 'Wave delay: 1000ms'))
    assert.is_true(has_report('info', 'Auto-close tracked buffers: no'))
    assert.is_true(has_report('ok', 'Diagnostic codes configured: 0'))
  end)

  it('continues checking when the shell cannot be opened', function()
    io.popen = function()
      return nil
    end
    health.check()
    assert.is_true(has_report('info', 'No LSP clients attached to current buffer'))
    assert.is_true(has_report('ok', 'Diagnostic codes configured: 2'))
  end)

  it('does not diagnose an unlimited or unknown descriptor limit as low', function()
    for _, value in ipairs({ 'unlimited', 'unknown', '0' }) do
      limit = value
      reports = {}
      health.check()
      for _, report in ipairs(reports) do
        assert.is_nil(report[2]:find('File descriptor limit', 1, true))
      end
      assert.is_true(has_report('ok', 'Diagnostic codes configured: 2'))
    end
  end)
end)
