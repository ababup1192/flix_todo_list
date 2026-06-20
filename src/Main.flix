///
/// ターミナル（controller）から logic スレッドへ送る指令。
///
/// `Apply` は実行すべき操作、`Shutdown` は logic スレッドを終了させて region を join するための封筒。
///
mod App {
    pub enum ToLogic {
        case Apply(Todo.TodoAction)
        case Shutdown
    }
}

///
/// logic スレッド。操作チャネルを待ち、`Apply` ならドメインに適用して新しい一覧を返す。
///
/// IO を一切持たず、ドメイン（`Todo.apply`）の唯一の実行主体。`Shutdown` で終了する。
///
def logicLoop(actionRx: Receiver[App.ToLogic], listTx: Sender[Todo.TodoList], list: Todo.TodoList): Unit \ {Chan, NonDet} =
    match Channel.recv(actionRx) {
        case App.ToLogic.Shutdown   => ()
        case App.ToLogic.Apply(act) =>
            let updated = Todo.apply(act, list);
            Channel.send(updated, listTx);
            logicLoop(actionRx, listTx, updated)
    }

///
/// 操作を logic へ送り、更新後の一覧を受け取る（同期往復）。操作が無ければ現在の一覧を返す。
///
def nextList(
    actionTx: Sender[App.ToLogic],
    listRx: Receiver[Todo.TodoList],
    list: Todo.TodoList,
    action: Option[Todo.TodoAction]
): Todo.TodoList \ {Chan, NonDet} =
    match action {
        case None      => list
        case Some(act) =>
            Channel.send(App.ToLogic.Apply(act), actionTx);
            Channel.recv(listRx)
    }

///
/// カーソルを一覧の有効範囲に正規化した操作状態を返す（controller と transition で共有）。
///
def normalize(uiState: Ui.UiState, list: Todo.TodoList): Ui.UiState =
    { cursor = Terminal.clampCursor(uiState#cursor, list) | uiState }

///
/// 1 キー操作後の状態。
///
enum Outcome {
    ///
    /// 続行（正規化済みの操作状態と新しい一覧）。
    ///
    case Continue(Ui.UiState, Todo.TodoList)
    ///
    /// 終了。
    ///
    case Quit
}

///
/// 1 キー分の純粋な状態遷移モデル：handleKey →（操作があれば Todo.apply）→ カーソル正規化。
///
/// channel 構成を維持するため controller 自身はこれを使わない（apply は logic スレッド経由）が、
/// controller が channel 越しに行う合成と等価。テストはこの 1 関数で 1 キー操作を検証する。
///
def transition(key: Terminal.Key, uiState: Ui.UiState, list: Todo.TodoList): Outcome =
    match Terminal.handleKey(key, uiState) {
        case Terminal.Step.Stop    => Outcome.Quit
        case Terminal.Step.Stay(r) =>
            let newList = match r#action {
                case None      => list
                case Some(act) => Todo.apply(act, list)
            };
            Outcome.Continue(normalize(r#uiState, newList), newList)
    }

///
/// controller（main 主線）。
///
/// 1 ループ＝「カーソルを正規化 → 描画 → 1 キー読取 → handleKey →（操作があれば）logic へ送って
/// 新しい一覧を受け取る／終了なら Shutdown を送る」。
/// カーソルの正規化（normalize）はこのループ先頭の 1 箇所だけで行う。描画もここだけ。
///
def controller(
    actionTx: Sender[App.ToLogic],
    listRx: Receiver[Todo.TodoList],
    uiState: Ui.UiState,
    list: Todo.TodoList
): Unit \ {IO, Chan, NonDet, Terminal.Keyboard} =
    let normalized = normalize(uiState, list);   // ★唯一の clamp（transition と共有）
    Terminal.draw(normalized, list);
    match Terminal.handleKey(Terminal.Keyboard.readKey(), normalized) {
        case Terminal.Step.Stop    => Channel.send(App.ToLogic.Shutdown, actionTx)         // 終了（非再帰）
        case Terminal.Step.Stay(r) => controller(actionTx, listRx, r#uiState, nextList(actionTx, listRx, list, r#action))
    }

///
/// 起動すると TODO リストが対話状態で表示される。
///
/// カーソル（↑↓）で行を選び、Space/Enter でチェック切替（完了は取り消し線）。末尾の「追加」行を選ぶと
/// 文字入力に切り替わり、Enter で新しいタスクを作れる。`d` で削除、`q`/ESC で終了。
///
/// IO はすべて Terminal 側（`runWithRawTerminal`/`draw`/`Keyboard`）にあり、ここはチャネル配線と
/// logic スレッドの起動だけを行う。ドメインへの適用は logic スレッドが Channel 経由で担う。
///
def main(): Unit \ {Chan, NonDet, IO} =
    run {
        region rc {
            let (actionTx, actionRx) = Channel.buffered(1);   // controller → logic（操作 / Shutdown）
            let (listTx,   listRx)   = Channel.buffered(1);   // logic → controller（更新後の一覧）
            let initial =
                { label = "歯磨き", done = false } ::
                { label = "買い物", done = false } ::
                { label = "掃除",   done = false } :: Nil;
            spawn { logicLoop(actionRx, listTx, initial) } @ rc;   // Shutdown 受信で return → region が join
            controller(actionTx, listRx, { cursor = 0, mode = Ui.Mode.Browsing }, initial)
        }
    } with Terminal.runWithRawTerminal 
      with Sys.Process.runWithIO
