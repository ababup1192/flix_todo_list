// ドメイン層（Todo.apply）のテスト。題材 sample()・射影 labels/doneStates は TestSupport.flix にある。
// 歯磨き・買い物・掃除の 3 タスク（すべて未チェック）を題材にする。

// ───────────────────────────── 追加 ─────────────────────────────

///
/// AddTask は先頭にタスクを足す（新しいものが上）。
///
@Test
def testAddTaskPrepends(): Unit \ Assert =
    Assert.assertEq(
        expected = "ジム" :: "歯磨き" :: "買い物" :: "掃除" :: Nil,
        labels(Todo.apply(Todo.TodoAction.AddTask("ジム"), sample())))

// ───────────────────────────── 反転 ─────────────────────────────

///
/// ToggleTask(1)（買い物）を完了にすると、その項目は末尾へ回る。
///
///   歯磨き / [x]買い物 / 掃除  →  歯磨き / 掃除 / [x]買い物
///
@Test
def testToggleMovesDoneToBottom(): Unit \ Assert =
    Assert.assertEq(
        expected = ("歯磨き" :: "掃除" :: "買い物" :: Nil, false :: false :: true :: Nil),
        let result = Todo.apply(Todo.TodoAction.ToggleTask(1), sample());
        (labels(result), doneStates(result)))

// ───────────────────────────── 削除 ─────────────────────────────

///
/// DeleteTask(0) は先頭（歯磨き）を取り除く。
///
@Test
def testDeleteRemovesTarget(): Unit \ Assert =
    Assert.assertEq(
        expected = "買い物" :: "掃除" :: Nil,
        labels(Todo.apply(Todo.TodoAction.DeleteTask(0), sample())))

// ─────────────────────────── 連続適用 ───────────────────────────

///
/// 追加 → 反転 → 削除 を順に畳み込んで適用する。
///
///   初期:            歯磨き / 買い物 / 掃除
///   AddTask("ジム"): ジム / 歯磨き / 買い物 / 掃除      （先頭に追加）
///   ToggleTask(3):   ジム / 歯磨き / 買い物 / [x]掃除   （index3=掃除を完了→末尾へ）
///   DeleteTask(0):          歯磨き / 買い物 / [x]掃除   （index0=ジムを削除）
///
@Test
def testSequenceOfActions(): Unit \ Assert =
    let actions =
        Todo.TodoAction.AddTask("ジム") ::
        Todo.TodoAction.ToggleTask(3) ::
        Todo.TodoAction.DeleteTask(0) :: Nil;
    let result = List.foldLeft((list, action) -> Todo.apply(action, list), sample(), actions);
    Assert.assertEq(
        expected = ("歯磨き" :: "買い物" :: "掃除" :: Nil, false :: false :: true :: Nil),
        (labels(result), doneStates(result)))
