local loader = require('biscuit.loader')
local actions = require('biscuit.actions')
local formatters = require('biscuit.formatters')

describe('biscuit command routing', function()
  local originals
  local calls

  before_each(function()
    require('biscuit').setup({ codes = { 'configured' } })
    calls = {}
    originals = {
      load_files = loader.load_files,
      apply_actions = actions.apply_actions,
      format_buffers = formatters.format_buffers,
    }
    loader.load_files = function(opts)
      table.insert(calls, { operation = 'load', opts = opts })
    end
    actions.apply_actions = function(opts)
      table.insert(calls, { operation = 'fix', opts = opts })
    end
    formatters.format_buffers = function(opts)
      table.insert(calls, { operation = 'format', opts = opts })
    end
  end)

  after_each(function()
    loader.load_files = originals.load_files
    actions.apply_actions = originals.apply_actions
    formatters.format_buffers = originals.format_buffers
  end)

  it('leaves LoadLSP defaults to the loader when no arguments are supplied', function()
    vim.cmd('LoadLSP')
    assert.same({ { operation = 'load', opts = {} } }, calls)
  end)

  it('routes extension-only arguments without treating them as a folder', function()
    vim.cmd('LoadLSP   biscuit_test_extension   biscuit_other_extension')
    assert.same({
      {
        operation = 'load',
        opts = { extensions = { 'biscuit_test_extension', 'biscuit_other_extension' } },
      },
    }, calls)
  end)

  it('separates an existing directory from extension arguments', function()
    vim.cmd('LoadLSP . lua vim')
    assert.same({
      {
        operation = 'load',
        opts = { folder = vim.fn.expand('.'), extensions = { 'lua', 'vim' } },
      },
    }, calls)
  end)

  it('leaves extensions unspecified for directory-only loads', function()
    vim.cmd('LoadLSP .')
    assert.same({ { operation = 'load', opts = { folder = vim.fn.expand('.') } } }, calls)
  end)

  it('leaves ApplyFixes codes unset so configured codes can be used', function()
    vim.cmd('ApplyFixes')
    assert.same({ { operation = 'fix', opts = { dry_run = false } } }, calls)
    assert.same({ 'configured' }, require('biscuit').config.codes)
  end)

  it('routes explicit codes and bang independently on repeated invocations', function()
    vim.cmd('ApplyFixes!   123   unused-variable')
    vim.cmd('ApplyFixes other')
    assert.same({
      { operation = 'fix', opts = { codes = { '123', 'unused-variable' }, dry_run = true } },
      { operation = 'fix', opts = { codes = { 'other' }, dry_run = false } },
    }, calls)
    assert.same({ 'configured' }, require('biscuit').config.codes)
  end)

  it('supports dry runs with configured codes and no explicit arguments', function()
    vim.cmd('ApplyFixes!')
    assert.same({ { operation = 'fix', opts = { dry_run = true } } }, calls)
  end)

  it('routes FormatBuffers bang without retaining it for the next invocation', function()
    vim.cmd('FormatBuffers!')
    vim.cmd('FormatBuffers')
    assert.same({
      { operation = 'format', opts = { dry_run = true } },
      { operation = 'format', opts = { dry_run = false } },
    }, calls)
  end)
end)
