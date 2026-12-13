-- Nix installs the parsers. Start highlighting only where one is available.
vim.api.nvim_create_autocmd('FileType', {
    callback = function(event)
        local lang = vim.treesitter.language.get_lang(event.match)
        if lang and vim.treesitter.language.add(lang) then
            vim.treesitter.start(event.buf, lang)
            if vim.treesitter.query.get(lang, 'indents') then
                vim.bo[event.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
            end
        end
    end,
})
