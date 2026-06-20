# todo-flix

[Flix](https://flix.dev/) を学ぶためのトイアプリ。ターミナル上で動く対話的な TODO リストです。

矢印キーで行を選び、Space/Enter でチェックを切り替え、文字入力で新しいタスクを追加できます。題材はシンプルですが、**IO・ドメイン・描画・操作ポリシーをレイヤで分離する**書き方や、**Channel と region を使った logic スレッドの分離**、**純粋関数中心のテスト**といった Flix の機能をひととおり練習することを狙っています。

```
TODO リスト   ↑/↓ 移動 ・ Space/Enter 選択 ・ d 削除 ・ q 終了

  ＋ タスクを追加
❯ [ ] 歯磨き
  [ ] 買い物
  [x] 掃除
```

## 動かす

[Flix](https://flix.dev/) (JDK 21 以上) が必要です。このリポジトリには [devbox](https://www.jetify.com/devbox) の設定が含まれており、`devbox shell` に入ると JDK 21 と `bin/flix` ラッパーが PATH に通ります。

```bash
flix run     # アプリを起動（対話的な TODO リスト）
flix test    # テストを実行
flix check   # 型・効果チェックのみ
```

devbox を使わない場合は、[flix.jar](https://github.com/flix/flix/releases) を直接呼び出しても同じです（バージョンは `flix.toml` の `flix = "..."` を参照）。

```bash
java -jar flix.jar run
java -jar flix.jar test
```

## 操作方法

| キー | ブラウジング中 | 入力中 |
|------|----------------|--------|
| `↑` / `↓` | カーソル移動 | （無視） |
| `Space` / `Enter` | 先頭「追加」行なら入力開始 / タスク行ならチェック切替 | Enter で確定 |
| 文字 | `q` で終了 / `d` でカーソル行を削除 | バッファに追記 |
| `Backspace` | （何もしない） | 1 文字削除 |
| `Esc` | 終了 | 入力を取り消してブラウジングへ |

チェックを付けたタスクは取り消し線になり、一覧の下へ自動的に並べ替えられます。

## 構成

ソースは `src/`、テストは `test/` にあります。依存方向は「外側（IO）→ 内側（純粋）」の一方向で、内側の層は外側を知りません。

| ファイル | 役割 |
|----------|------|
| `Todo.flix` | ドメイン層（純粋）。`TodoList` / `TodoAction` と、操作を適用する `apply`。IO も Channel も持たない、状態遷移の唯一の定義。 |
| `Ui.flix` | 操作状態の型（View Model）。カーソル位置とモード（ブラウジング / 入力中）。操作にも描画にも属さない中立の葉。 |
| `Renderer.flix` | 描画レイヤ（純粋）。操作状態と一覧を画面文字列へ射影する。出力そのものは行わない。 |
| `Terminal.flix` | 端末レイヤ。raw モードの入出力（IO）と、生バイト→`Key`→操作ポリシー（`handleKey`）。`Keyboard` 効果で「1 キー読む」を抽象化。 |
| `Main.flix` | 配線。Channel で controller ⇄ logic スレッドをつなぎ、region で logic スレッドの寿命を管理する。 |

```
Main ──spawn/region──> logicLoop ──> Todo.apply   (ドメイン)
  │                                     ▲
  └─> Terminal (IO) ──> handleKey ──────┘
            │
            └─> Renderer.view (描画)  <── Ui.UiState
```

ドメインへの適用（`Todo.apply`）はメインスレッドではなく、Channel 経由で logic スレッドが担います。`Main.flix` の `transition` は、この Channel 越しの往復と等価な純粋関数で、1 キー操作をテスト 1 つで検証できるようにしてあります。

## テスト

純粋な層（`Todo` / `Renderer` / `Terminal` の `handleKey` 系）を中心にユニットテストを置いています。`Renderer` は ESC 文字を引数で受け取れるため、取り消し線などの装飾もテストから目印文字で検証できます。

```bash
flix test
```

GitHub Actions（`.github/workflows/build-and-test.yaml`）で、push / PR ごとに `flix.toml` のバージョンに合わせて `check` と `test` を実行します。

## ライセンス

[MIT](LICENSE.md)
