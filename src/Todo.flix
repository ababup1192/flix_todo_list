///
/// TODO の純粋なドメイン層。
///
/// 一覧（`TodoList`）と、それに対する操作（`TodoAction`）と、操作を適用する `apply` だけを持つ。
/// IO も Channel もカーソルもモードも一切含まない。ここが「何が正しい状態遷移か」の唯一の定義。
///
mod Todo {

    ///
    /// タスク 1 件分のデータ。
    ///
    /// - `label`: 画面に表示する文言（例: "歯磨き"）。
    /// - `done` : チェック済みかどうか。
    ///
    pub type alias Task = {
        label = String,
        done = Bool
    }

    ///
    /// 表示する順番に並んだタスク一覧。
    ///
    pub type alias TodoList = List[Task]

    ///
    /// 一覧に対する操作。ターミナル側から Channel で送られてくる。
    ///
    pub enum TodoAction with Eq, ToString {
        ///
        /// 先頭にタスクを追加する（新しいものほど上に並ぶ）。引数は新タスクの文言。
        /// 新規タスクは常に未完了なので、`done` は持たず `apply` 側で `false` を補う。
        ///
        case AddTask(String)
        ///
        /// 指定した位置（0 始まり）のタスクのチェックを反転する。
        ///
        case ToggleTask(Int32)
        ///
        /// 指定した位置（0 始まり）のタスクを削除する。
        ///
        case DeleteTask(Int32)
    }

    ///
    /// 操作 `action` を一覧 `list` に適用した、新しい一覧を返す。
    ///
    /// 適用後は必ず「未完了タスクを上・完了タスクを下」に並べ替える（チェックを付けたら後ろへ回る）。
    /// `ToggleTask` / `DeleteTask` の `index` は、呼び出し側（controller の `clampCursor`）で
    /// 有効な範囲に丸められている前提。
    ///
    pub def apply(action: TodoAction, list: TodoList): TodoList =
        let updated = match action {
            case TodoAction.AddTask(label)    => { label = label, done = false } :: list
            case TodoAction.ToggleTask(index) => toggleAt(index, list)
            case TodoAction.DeleteTask(index) => deleteAt(index, list)
        };
        sortDoneToBottom(updated)

    ///
    /// 未完了タスクを上に、完了タスクを下にまとめる（それぞれの相対順は保つ）。
    ///
    def sortDoneToBottom(list: TodoList): TodoList =
        List.append(
            List.filter(task -> not task#done, list),
            List.filter(task -> task#done, list))

    ///
    /// 位置 `index` のタスクだけ `done` を反転する。`index` は呼び出し側で有効範囲に保証される。
    ///
    def toggleAt(index: Int32, list: TodoList): TodoList =
        region rc {
            let tasks = List.toArray(rc, list);
            let task = Array.get(index, tasks);
            Array.put({ done = not task#done | task }, index, tasks);
            Array.toList(tasks)
        }

    ///
    /// 位置 `index` のタスクを取り除く。`index` は呼び出し側で有効範囲に保証される。
    ///
    def deleteAt(index: Int32, list: TodoList): TodoList =
        region rc {
            let tasks = MutList.empty(rc);
            MutList.pushAll(list, tasks);
            MutList.remove(index, tasks);
            MutList.toList(tasks)
        }

}
