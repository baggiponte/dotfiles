-- Eager: its plugin/ only defines the command.
require('baggiponte.defer').on_keys({
  {
    'q',
    '<cmd>Sayonara<CR>',
    mode = { 'n', 'v' },
    desc = 'Sayonara: quit current buffer',
  },
  -- Not `Q`: since 0.13 it places multicursors (:h Q).
  {
    '<leader>Q',
    '<cmd>Sayonara!<CR>',
    mode = { 'n', 'v' },
    desc = 'Sayonara: force quit current buffer',
  },
})
