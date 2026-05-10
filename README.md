# IMESwitcher

macOS の入力ソースを CLI から切り替える小さな Swift ツールです。

```sh
swift build -c release
.build/release/ime-switcher en
.build/release/ime-switcher ja
.build/release/ime-switcher toggle
```

日本語入力が複数ある場合は、デフォルトで Google 日本語入力を優先します。別の入力ソースを使いたい場合は、`list` で確認できる `sourceID` / `modeID` / 表示名を `--ja-source` で指定できます。

```sh
.build/release/ime-switcher --ja-source com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese ja
.build/release/ime-switcher --ja-source "Apple" toggle
```

インストール先のデフォルトは `~/.local/bin` です。フォルダが存在しない場合はエラーになります。

```sh
./install.sh
./install.sh /path/to/bin
```

Neovim から呼ぶ場合は出力を抑えるために `--quiet` を付けます。

```lua
local ime_switcher = vim.fn.expand("~/.local/bin/ime-switcher")

vim.api.nvim_create_autocmd({ "TermEnter", "BufEnter", "WinEnter" }, {
  callback = function(args)
    if vim.bo[args.buf].buftype == "terminal" then
      vim.fn.jobstart({ ime_switcher, "--quiet", "en" }, { detach = true })
    end
  end,
})
```

現在の入力ソースや検出できる入力ソースを確認するには次を使います。

```sh
.build/release/ime-switcher current
.build/release/ime-switcher list
```
