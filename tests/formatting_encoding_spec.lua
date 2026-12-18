local formatters = require('biscuit.formatters')

describe('biscuit formatting offset encoding', function()
  local originals
  local bufnr

  before_each(function()
    require('biscuit').setup({ auto_save = false })
    bufnr = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { 'a😀bc' })
    originals = {
      list_bufs = vim.api.nvim_list_bufs,
      get_clients = vim.lsp.get_clients,
      get_client_by_id = vim.lsp.get_client_by_id,
      buf_request = vim.lsp.buf_request,
      defer_fn = vim.defer_fn,
      notify = vim.notify,
    }
    vim.api.nvim_list_bufs = function()
      return { bufnr }
    end
    vim.lsp.get_clients = function()
      return { {
        supports_method = function()
          return true
        end,
      } }
    end
    vim.defer_fn = function(callback)
      callback()
    end
    vim.notify = function() end
  end)

  after_each(function()
    vim.api.nvim_list_bufs = originals.list_bufs
    vim.lsp.get_clients = originals.get_clients
    vim.lsp.get_client_by_id = originals.get_client_by_id
    vim.lsp.buf_request = originals.buf_request
    vim.defer_fn = originals.defer_fn
    vim.notify = originals.notify
    vim.api.nvim_buf_delete(bufnr, { force = true })
  end)

  it('skips edits from a disconnected client and completes the queue', function()
    local messages = {}
    vim.notify = function(message)
      table.insert(messages, message)
    end
    vim.lsp.get_client_by_id = function()
      return nil
    end
    vim.lsp.buf_request = function(_, _, _, callback)
      callback(nil, {
        {
          range = { start = { line = 0, character = 0 }, ['end'] = { line = 0, character = 1 } },
          newText = 'X',
        },
      }, { client_id = 42 })
    end

    formatters.format_buffers()

    assert.same({ 'a😀bc' }, vim.api.nvim_buf_get_lines(bufnr, 0, -1, false))
    assert.is_truthy(table.concat(messages, '\n'):find('formatting client disconnected', 1, true))
    assert.is_truthy(table.concat(messages, '\n'):find('Formatted 0 buffers, 1 failed', 1, true))
  end)

  for _, case in ipairs({
    { encoding = 'utf-8', start = 5, finish = 6 },
    { encoding = 'utf-16', start = 3, finish = 4 },
    { encoding = 'utf-32', start = 2, finish = 3 },
  }) do
    it('applies ' .. case.encoding .. ' edits using the responding client encoding', function()
      vim.lsp.get_client_by_id = function(client_id)
        assert.equals(42, client_id)
        return { offset_encoding = case.encoding }
      end
      vim.lsp.buf_request = function(candidate, method, _, callback)
        assert.equals(bufnr, candidate)
        assert.equals('textDocument/formatting', method)
        callback(nil, {
          {
            range = {
              start = { line = 0, character = case.start },
              ['end'] = { line = 0, character = case.finish },
            },
            newText = 'B',
          },
        }, { client_id = 42 })
      end

      formatters.format_buffers()

      assert.same({ 'a😀Bc' }, vim.api.nvim_buf_get_lines(bufnr, 0, -1, false))
    end)
  end
end)
