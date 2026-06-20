// ─────────────────────── テスト用の補助関数 ───────────────────────
// 共通の題材・射影（sample / firstDone / browsingAt / editingWith / labels / doneStates）は
// TestSupport.flix にある。
//
// 比較は派生 Eq による値の直接比較に寄せ、ToString は失敗メッセージ専用（誤通過しない）。
// レコードを内包する Step / Outcome だけは ToString が無いため、分岐ロジックを持たない射影で
// タプルへ落として比較する。

/// Step を比較可能なタプルへ落とす（Stop→None / Stay→各値を素に取り出すだけ・計算や条件分岐なし）。
def stepFields(step: Terminal.Step): Option[(Int32, Ui.Mode, Option[Todo.TodoAction])] =
    match step {
        case Terminal.Step.Stop    => None
        case Terminal.Step.Stay(r) => Some((r#uiState#cursor, r#uiState#mode, r#action))
    }

/// Outcome を比較可能なタプル（文言一覧, カーソル）へ落とす（Quit はセンチネル）。
def summarize(outcome: Outcome): (List[String], Int32) =
    match outcome {
        case Outcome.Quit                    => (Nil, -1)
        case Outcome.Continue(uiState, list) => (labels(list), uiState#cursor)
    }

// ───────────────────────────── clampCursor ─────────────────────────────

@Test
def testClampInRange(): Unit \ Assert =
    Assert.assertEq(expected = 1, Terminal.clampCursor(1, sample()))

/// 上限は「追加」行 = タスク件数(3)。
@Test
def testClampUpperBound(): Unit \ Assert =
    Assert.assertEq(expected = 3, Terminal.clampCursor(99, sample()))

@Test
def testClampNegative(): Unit \ Assert =
    Assert.assertEq(expected = 0, Terminal.clampCursor(-5, sample()))

/// 空リストでも 0（追加行のみ）。
@Test
def testClampEmptyList(): Unit \ Assert =
    Assert.assertEq(expected = 0, Terminal.clampCursor(0, Nil))

// ───────────────────────────── decodeArrow ─────────────────────────────

@Test
def testDecodeArrowUp(): Unit \ Assert =
    Assert.assertEq(expected = Terminal.Key.ArrowUp, Terminal.decodeArrow(65))

@Test
def testDecodeArrowDown(): Unit \ Assert =
    Assert.assertEq(expected = Terminal.Key.ArrowDown, Terminal.decodeArrow(66))

@Test
def testDecodeArrowUnknown(): Unit \ Assert =
    Assert.assertEq(expected = Terminal.Key.Ignore, Terminal.decodeArrow(67))

// ──────────────────────────── decodeControl ────────────────────────────

/// LF(10) も CR(13) も Enter（CR 取りこぼし回帰の検出）。
@Test
def testDecodeControlEnterBoth(): Unit \ Assert =
    Assert.assertEq(
        expected = (Some(Terminal.Key.Enter), Some(Terminal.Key.Enter)),
        (Terminal.decodeControl(10), Terminal.decodeControl(13)))

@Test
def testDecodeControlSpace(): Unit \ Assert =
    Assert.assertEq(expected = Some(Terminal.Key.Space), Terminal.decodeControl(32))

/// BS(8) も DEL(127) も Backspace。
@Test
def testDecodeControlBackspaceBoth(): Unit \ Assert =
    Assert.assertEq(
        expected = (Some(Terminal.Key.Backspace), Some(Terminal.Key.Backspace)),
        (Terminal.decodeControl(8), Terminal.decodeControl(127)))

@Test
def testDecodeControlEof(): Unit \ Assert =
    Assert.assertEq(expected = Some(Terminal.Key.Eof), Terminal.decodeControl(-1))

/// その他の制御文字（タブ=9）は Ignore。
@Test
def testDecodeControlOtherControlIgnored(): Unit \ Assert =
    Assert.assertEq(expected = Some(Terminal.Key.Ignore), Terminal.decodeControl(9))

/// 印字可能文字（'A'=65）は None → readKey が Printable に包む。
@Test
def testDecodeControlPrintableIsNone(): Unit \ Assert =
    Assert.assertEq(expected = (None : Option[Terminal.Key]), Terminal.decodeControl(65))

// ──────────────────────── handleKey（通常状態）────────────────────────
//
// 表示は「追加行(0) / 歯磨き(1) / 買い物(2) / 掃除(3)」。タスク行 cursor は一覧 index cursor-1。
// stepFields = (次cursor, 次mode, 送るaction)。handleKey は clamp も apply もしない。

/// ↓ は cursor を素の +1（丸めは controller 側）。
@Test
def testArrowDownAdvancesCursor(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((1, Ui.Mode.Browsing, None)),
        stepFields(Terminal.handleKey(Terminal.Key.ArrowDown, browsingAt(0))))

/// 先頭タスク(行1)で Enter → 一覧 index 0 のチェック切替。
@Test
def testTaskEnterTogglesAction(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((1, Ui.Mode.Browsing, Some(Todo.TodoAction.ToggleTask(0)))),
        stepFields(Terminal.handleKey(Terminal.Key.Enter, browsingAt(1))))

/// 追加行(0)で Enter → 入力モード（空バッファ）。
@Test
def testAddRowEnterEntersEditing(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((0, Ui.Mode.Editing(""), None)),
        stepFields(Terminal.handleKey(Terminal.Key.Enter, browsingAt(0))))

/// 先頭タスク(行1)で d → 一覧 index 0 を削除。
@Test
def testDeleteKeyEmitsDelete(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((1, Ui.Mode.Browsing, Some(Todo.TodoAction.DeleteTask(0)))),
        stepFields(Terminal.handleKey(Terminal.Key.Printable("d"), browsingAt(1))))

/// 追加行(0)では d は何もしない。
@Test
def testDeleteKeyOnAddRowNoop(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((0, Ui.Mode.Browsing, None)),
        stepFields(Terminal.handleKey(Terminal.Key.Printable("d"), browsingAt(0))))

@Test
def testQuitKeyStops(): Unit \ Assert =
    Assert.assertEq(
        expected = (None : Option[(Int32, Ui.Mode, Option[Todo.TodoAction])]),
        stepFields(Terminal.handleKey(Terminal.Key.Printable("q"), browsingAt(1))))

@Test
def testEscapeStops(): Unit \ Assert =
    Assert.assertEq(
        expected = (None : Option[(Int32, Ui.Mode, Option[Todo.TodoAction])]),
        stepFields(Terminal.handleKey(Terminal.Key.Escape, browsingAt(1))))

// ──────────────────────── handleKey（入力状態）────────────────────────

@Test
def testEditingAppendsChar(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((0, Ui.Mode.Editing("ジム"), None)),
        stepFields(Terminal.handleKey(Terminal.Key.Printable("ム"), editingWith(0, "ジ"))))

@Test
def testEditingBackspace(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((0, Ui.Mode.Editing("ジ"), None)),
        stepFields(Terminal.handleKey(Terminal.Key.Backspace, editingWith(0, "ジム"))))

@Test
def testEditingSpaceAppendsBlank(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((0, Ui.Mode.Editing("a "), None)),
        stepFields(Terminal.handleKey(Terminal.Key.Space, editingWith(0, "a"))))

/// 入力中の矢印は無視（バッファ不変）。
@Test
def testEditingArrowIgnored(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((0, Ui.Mode.Editing("ab"), None)),
        stepFields(Terminal.handleKey(Terminal.Key.ArrowUp, editingWith(0, "ab"))))

@Test
def testEditingEofStops(): Unit \ Assert =
    Assert.assertEq(
        expected = (None : Option[(Int32, Ui.Mode, Option[Todo.TodoAction])]),
        stepFields(Terminal.handleKey(Terminal.Key.Eof, editingWith(0, "x"))))

/// 入力確定 → AddTask を送り、Browsing に戻り、カーソルは先頭タスク(1)へ。
@Test
def testCommitAddsTaskAtTop(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((1, Ui.Mode.Browsing, Some(Todo.TodoAction.AddTask("ジム")))),
        stepFields(Terminal.handleKey(Terminal.Key.Enter, editingWith(0, "ジム"))))

/// 空白だけの確定は Browsing に戻り、操作は送らず、カーソルも据え置き(0)。
@Test
def testEmptyCommitDoesNothing(): Unit \ Assert =
    Assert.assertEq(
        expected = Some((0, Ui.Mode.Browsing, None)),
        stepFields(Terminal.handleKey(Terminal.Key.Enter, editingWith(0, "   "))))

// ─────────────────────── シナリオ（合成）テスト ───────────────────────
//
// transition = 1キー分の純粋遷移（handleKey → apply → 正規化）。controller と同じ合成を検証する。

/// 追加行で「ジム」を確定 → 先頭に追加され、カーソルがその新タスク(行1)を指す。
@Test
def testScenarioAddTaskEndToEnd(): Unit \ Assert =
    Assert.assertEq(
        expected = ("ジム" :: "歯磨き" :: "買い物" :: "掃除" :: Nil, 1),
        summarize(transition(Terminal.Key.Enter, editingWith(0, "ジム"), sample())))

/// 先頭タスク(行1)を Space でチェック → 完了して末尾へ回り、カーソルは行1のまま。
@Test
def testScenarioCheckMovesToBottom(): Unit \ Assert =
    Assert.assertEq(
        expected = ("買い物" :: "掃除" :: "歯磨き" :: Nil, 1),
        summarize(transition(Terminal.Key.Space, browsingAt(1), sample())))

/// 末尾タスク(行3)で d → 削除され、カーソルが範囲内（行2）に丸まる。
@Test
def testScenarioDeleteLastEndToEnd(): Unit \ Assert =
    Assert.assertEq(
        expected = ("歯磨き" :: "買い物" :: Nil, 2),
        summarize(transition(Terminal.Key.Printable("d"), browsingAt(3), sample())))
