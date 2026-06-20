// ─────────────── 描画（Renderer.view）のテスト ───────────────
// 題材・ビルダー（firstDone / browsingAt / editingWith）は TestSupport.flix にある。
// escapeChar に目印 "<E>" を渡し、行を取り出して文字列そのものを比較する（失敗時に差分が見えるように）。

///
/// view 出力の `index` 行目（0 始まり）を取り出す。
///
/// 行構成: 0=ヘッダー / 1=空行 / 2=追加行 / 3 以降=タスク（一覧 index j は 3+j 行目）。
///
def lineAt(index: Int32, uiState: Ui.UiState, list: Todo.TodoList): Option[String] =
    List.nth(index, String.lines(Renderer.view("<E>", uiState, list)))

/// 完了タスクの行は `[x]` ＋ 取り消し線エスケープで囲まれる。
@Test
def testViewStrikethroughOnDone(): Unit \ Assert =
    Assert.assertEq(
        expected = Some("  [x] <E>[9m歯磨き<E>[0m"),
        lineAt(3, browsingAt(0), firstDone()))   // 行3 = 一覧 index0（歯磨き, done）

/// 入力中は追加行が「❯ ＋ buffer▌」になる。
@Test
def testViewEditingRow(): Unit \ Assert =
    Assert.assertEq(
        expected = Some("❯ ＋ ジム▌"),
        lineAt(2, editingWith(2, "ジム"), firstDone()))   // 行2 = 追加行

/// 入力中はヘッダーが入力用に切り替わる。
@Test
def testViewEditingHeader(): Unit \ Assert =
    Assert.assertEq(
        expected = Some("新規タスク入力   文字入力 ・ Enter 確定 ・ Backspace 削除 ・ ESC 取消"),
        lineAt(0, editingWith(2, ""), firstDone()))   // 行0 = ヘッダー
