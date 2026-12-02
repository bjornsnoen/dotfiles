-- Use NVIM_CSHARP_LSP=omnisharp nvim for projects that need the legacy server.
local csharp_server = vim.env.NVIM_CSHARP_LSP or 'roslyn'
assert(csharp_server == 'roslyn' or csharp_server == 'omnisharp', 'NVIM_CSHARP_LSP must be roslyn or omnisharp')

local servers = {
    'clangd',
    'cssls',
    'dockerls',
    'eslint',
    'gopls',
    'jdtls',
    'jsonls',
    'kotlin_lsp',
    'lua_ls',
    'omnisharp',
    'phpactor',
    'prismals',
    'pylsp',
    'pyright',
    'rust_analyzer',
    'sqls',
    'svelte',
    'tailwindcss',
    'taplo',
    'terraformls',
    'twiggy_language_server',
    'vtsls',
    'yamlls',
    'astro',
}

return {
    'neovim/nvim-lspconfig',
    event = { 'BufReadPre', 'BufNewFile' },
    dependencies = {
        {
            'williamboman/mason-lspconfig.nvim',
            dependencies = {
                'williamboman/mason.nvim',
            },
        },
        'hrsh7th/cmp-nvim-lsp',
        'b0o/schemastore.nvim',
        'Hoffs/omnisharp-extended-lsp.nvim',
        {
            'ray-x/lsp_signature.nvim',
            opts = { select_signature_key = '<M-n>' },
        },
        {
            'seblyng/roslyn.nvim',
            cond = csharp_server == 'roslyn',
            opts = {},
        },
    },
    config = function()
        local opts = { noremap = true, silent = true }

        local function is_wsl()
            local release = vim.loop.os_uname().release:lower()
            return release:find('microsoft') ~= nil or release:find('wsl') ~= nil
        end

        local function omnisharp_cmd(exec)
            return {
                exec,
                '--languageserver',
                '--loglevel',
                'Error',
                '--hostPID',
                tostring(vim.fn.getpid()),
                '--encoding',
                'utf-8',
            }
        end

        local function get_omnisharp_exec()
            if is_wsl() then
                local win_bin = vim.env.WIN_OMNISHARP_CMD or vim.env.OMNISHARP_CMD
                if win_bin and win_bin ~= '' then
                    local expanded = vim.fn.expand(win_bin)
                    if vim.fn.executable(expanded) == 1 then
                        return expanded
                    end
                end
            end

            local mason_bin_dir = vim.fn.stdpath('data') .. '/mason/bin/'
            for _, candidate in ipairs({ 'omnisharp', 'OmniSharp' }) do
                local mason_bin = mason_bin_dir .. candidate
                if vim.fn.executable(mason_bin) == 1 then
                    return mason_bin
                end
            end

            if vim.fn.executable('omnisharp') == 1 then
                return 'omnisharp'
            end
        end
        -- We must do this here to ensure that the LSP servers are installed before we try to use them
        local masonLspConfig = require('mason-lspconfig')
        -- Only install omnisharp through Mason when it is the selected C# server.
        local ensure_installed = vim.tbl_filter(function(server)
            return server ~= 'omnisharp' or csharp_server == 'omnisharp'
        end, servers)
        masonLspConfig.setup({
            ensure_installed = ensure_installed,
            automatic_enable = false,
        })
        vim.keymap.set('n', '<Leader>[', function()
            vim.diagnostic.jump({ count = -1, float = false })
        end, opts)
        vim.keymap.set('n', '<Leader>]', function()
            vim.diagnostic.jump({ count = 1, float = false })
        end, opts)

        local on_attach = function(client, bufnr)
            vim.bo[bufnr].omnifunc = 'v:lua.vim.lsp.omnifunc'

            local bufopts = { noremap = true, silent = true, buffer = bufnr }
            vim.keymap.set('n', 'K', vim.lsp.buf.hover, bufopts)
            vim.keymap.set('n', '<C-k>', require('lsp_signature').toggle_float_win, bufopts)
            vim.keymap.set('n', '<F18>', vim.lsp.buf.rename, bufopts)
            vim.keymap.set('n', '<Leader>ca', vim.lsp.buf.code_action, bufopts)
            vim.keymap.set('x', '<Leader>ca', vim.lsp.buf.code_action, bufopts)

            if client.server_capabilities and client.server_capabilities.codeLensProvider then
                -- vim.lsp.codelens.enable() attaches an on_lines callback that
                -- re-requests (and re-resolves) every lens on each buffer change.
                -- For servers like lua_ls, each lens resolve is a workspace-wide
                -- reference search, causing "Searching in files..." progress spam
                -- on every keystroke. Suspend codelens while inserting and refresh
                -- on leave/save instead.
                vim.lsp.codelens.enable(true, { bufnr = bufnr })
                vim.api.nvim_create_autocmd('InsertEnter', {
                    buffer = bufnr,
                    callback = function()
                        vim.lsp.codelens.enable(false, { bufnr = bufnr })
                    end,
                })
                vim.api.nvim_create_autocmd({ 'InsertLeave', 'BufWritePost' }, {
                    buffer = bufnr,
                    callback = function()
                        vim.lsp.codelens.enable(true, { bufnr = bufnr })
                    end,
                })
            end

            -- Diagnostics float on hold
            vim.api.nvim_create_autocmd('CursorHold', {
                buffer = bufnr,
                callback = function()
                    local diagnostics_opts = {
                        focusable = false,
                        close_events = { 'BufLeave', 'CursorMoved', 'InsertEnter', 'FocusLost' },
                        border = 'rounded',
                        source = 'always',
                        prefix = ' ',
                        scope = 'cursor',
                    }
                    vim.diagnostic.open_float(nil, diagnostics_opts)
                end,
            })
            vim.diagnostic.config({ virtual_text = false })
        end

        local capabilities = vim.lsp.protocol.make_client_capabilities()
        if csharp_server == 'roslyn' then
            vim.lsp.config('roslyn', { on_attach = on_attach, capabilities = capabilities })
        end
        local omnisharp_extended = require('omnisharp_extended')
        local omnisharp_status = { started = false, ready = false }

        for _, server in ipairs(servers) do
            local settings
            local cmd_env
            local handlers
            local on_attach_fn = on_attach
            if server == 'lua_ls' then
                settings = {
                    Lua = {
                        diagnostics = {
                            globals = { 'vim', 'awesome', 'screen', 'bluez_monitor' },
                        },
                        codeLens = { enable = true },
                        format = {
                            enable = true,
                            defaultConfig = {
                                indent_style = 'space',
                                indent_size = 4,
                            },
                        },
                        workspace = {
                            maxPreload = 2000,
                            preloadFileSize = 1000,
                            checkThirdParty = false,
                        },
                    },
                }
            elseif server == 'jsonls' then
                settings = {
                    json = {
                        schemas = require('schemastore').json.schemas(),
                        validate = { enable = true },
                    },
                }
            elseif server == 'omnisharp' then
                settings = {
                    FormattingOptions = {
                        EnableEditorConfigSupport = true,
                        OrganizeImports = nil,
                    },
                    MsBuild = {
                        LoadProjectsOnDemand = true,
                    },
                    RoslynExtensionsOptions = {
                        EnableAnalyzersSupport = false,
                        EnableImportCompletion = true,
                        AnalyzeOpenDocumentsOnly = true,
                        EnableDecompilationSupport = true,
                    },
                    Sdk = {
                        IncludePrereleases = false,
                    },
                }
                cmd_env = {
                    OMNISHARP_USE_MODERN_NET = 'true',
                    DOTNET_ROOT = vim.env.DOTNET_ROOT or vim.fn.expand('~/.dotnet'),
                    OMNISHARP_LOGLEVEL = 'quiet',
                }
                handlers = {
                    ['textDocument/definition'] = omnisharp_extended.handler,
                    ['textDocument/typeDefinition'] = omnisharp_extended.handler,
                    ['textDocument/implementation'] = omnisharp_extended.handler,
                }
                on_attach_fn = function(client, bufnr)
                    client.server_capabilities.semanticTokensProvider = nil

                    if not omnisharp_status.ready then
                        vim.notify('OmniSharp ready', { title = 'LSP (C#)', timeout = 1500 })
                        omnisharp_status.ready = true
                    end
                    return on_attach(client, bufnr)
                end
            elseif server == 'yamlls' then
                settings = {
                    yaml = {
                        keyOrdering = false,
                    },
                }
            elseif server == 'pylsp' then
                settings = {
                    pylsp = {
                        plugins = {
                            flake8 = {
                                enabled = true,
                                executable = '.venv/bin/flake8',
                                maxLineLength = 120,
                            },
                            pycodestyle = { enabled = false },
                            mccabe = { enabled = false },
                            pyflakes = { enabled = false },
                        },
                    },
                }
            elseif server == 'pyright' then
                settings = {
                    pyright = {
                        disableOrganizeImports = true,
                        disableTaggedHints = true,
                    },
                    python = {
                        analysis = {
                            diagnosticSeverityOverrides = {
                                reportUnreachable = 'none',
                            },
                        },
                    },
                }
            elseif server == 'vtsls' then
                settings = {
                    vtsls = {
                        autoUseWorkspaceTsdk = true,
                    },
                    typescript = {
                        referencesCodeLens = { enabled = true },
                        implementationsCodeLens = { enabled = true },
                    },
                    javascript = {
                        referencesCodeLens = { enabled = true },
                        implementationsCodeLens = { enabled = true },
                    },
                }
            elseif server == 'eslint' then
                local base_on_attach = vim.lsp.config.eslint and vim.lsp.config.eslint.on_attach
                on_attach_fn = function(client, bufnr)
                    if base_on_attach then
                        base_on_attach(client, bufnr)
                    end
                    return on_attach(client, bufnr)
                end
            end

            local common = {
                on_attach = on_attach_fn,
                -- flags = lsp_flags,
                capabilities = capabilities,
                settings = settings,
                cmd_env = cmd_env,
                handlers = handlers,
            }
            local base = vim.lsp.config[server] or {}

            local conf = vim.tbl_deep_extend('force', base, common)
            if server == 'astro' then
                conf.before_init = function(_, config)
                    local tsdk = require('lspconfig.util').get_typescript_server_path(config.root_dir)
                    if tsdk == '' then
                        tsdk = vim.fn.stdpath('data') .. '/mason/packages/astro-language-server/node_modules/typescript/lib'
                    end
                    config.init_options.typescript.tsdk = tsdk
                end
            elseif server == 'omnisharp' then
                local exec = get_omnisharp_exec()
                if exec then
                    conf.cmd = omnisharp_cmd(exec)
                end
            elseif server == 'kotlin_lsp' and vim.fn.executable('faketime') == 1 then
                -- intellij-server build is time-bombed; pin clock to keep it running
                conf.cmd = { 'faketime', '2026-06-04', 'intellij-server', '--stdio' }
            end
            vim.lsp.config(server, conf)
            if server ~= 'omnisharp' or csharp_server == 'omnisharp' then
                vim.lsp.enable(server)
            end
        end
    end,
}
