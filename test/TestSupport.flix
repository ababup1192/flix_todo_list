// ─────────────── テスト共通の題材・操作状態ビルダー（複数テストで共有）───────────────

///
/// 歯磨き・買い物・掃除の 3 タスク（すべて未チェック）。先頭が追加行なので、タスク行は cursor 1..3。
///
def sample(): Todo.TodoList =
    { label = "歯磨き", done = false } ::
    { label = "買い物", done = false } ::
    { label = "掃除",   done = false } :: Nil

///
/// 先頭タスクだけチェック済みの一覧（取り消し線の確認用）。
///
def firstDone(): Todo.TodoList =
    { label = "歯磨き", done = true } ::
    { label = "買い物", done = false } :: Nil

///
/// 通常状態で cursor を指定した操作状態。
///
def browsingAt(cursor: Int32): Ui.UiState =
    { cursor = cursor, mode = Ui.Mode.Browsing }

///
/// 入力状態（バッファ指定）の操作状態。
///
def editingWith(cursor: Int32, buffer: String): Ui.UiState =
    { cursor = cursor, mode = Ui.Mode.Editing(buffer) }

///
/// 各タスクの文言だけを上から順に取り出す（文字列一覧で比較するため）。
///
def labels(list: Todo.TodoList): List[String] =
    List.map(task -> task#label, list)

///
/// 各タスクのチェック状態だけを上から順に取り出す（Bool 一覧で比較するため）。
///
def doneStates(list: Todo.TodoList): List[Bool] =
    List.map(task -> task#done, list)
