// Copyright 2025 International Digital Economy Academy
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
/// Internal Vi-style editor layer on top of `moon_cosmic.Editor`.
pub(all) enum ViMode {
  Normal
  Insert
  Visual
  VisualLine
  Search
}

///|
pub(all) enum ViOperator {
  Delete
  Change
  Yank
}

///|
fn vi_motion_for_key(key : Char) -> @cosmic.Motion? {
  if key == 'h' {
    Some(Left)
  } else if key == 'j' {
    Some(Down)
  } else if key == 'k' {
    Some(Up)
  } else if key == 'l' {
    Some(Right)
  } else if key == 'w' {
    Some(NextWord)
  } else if key == 'b' {
    Some(PreviousWord)
  } else if key == 'e' {
    Some(RightWord)
  } else if key == '0' {
    Some(Home)
  } else if key == '$' {
    Some(End)
  } else {
    None
  }
}

///|
fn vi_with_visual_selection(
  editor : @cosmic.Editor,
  mode : ViMode,
) -> @cosmic.Editor {
  match mode {
    Visual => editor.set_selection(Normal(editor.cursor()))
    VisualLine => editor.set_selection(Line(editor.cursor()))
    _ => editor
  }
}

///|
fn vi_delete_current_line(editor : @cosmic.Editor) -> @cosmic.Editor {
  let cursor = editor.cursor()
  let line = cursor.line
  let lines = editor.buffer().lines()
  if line < 0 || line >= lines.length() {
    return editor
  }
  let end = lines[line].text().length()
  editor.delete_range(
    @cosmic.Cursor::new(line, 0),
    @cosmic.Cursor::new(line, end),
  )
}

///|
fn vi_copy_current_line(editor : @cosmic.Editor) -> String? {
  let cursor = editor.cursor()
  let line = cursor.line
  let lines = editor.buffer().lines()
  if line < 0 || line >= lines.length() {
    return None
  }
  let line0 = lines[line]
  Some(line0.text() + line0.ending().as_str())
}

///|
fn string_append_char(s : String, ch : Char) -> String {
  let sb = StringBuilder(capacity=s.length() + ch.utf16_len())
  sb.write_string(s)
  sb.write_char(ch)
  sb.to_string()
}

///|
fn string_pop_last_char(s : String) -> String {
  if s.length() == 0 {
    return s
  }
  let mut last = 0
  for p in s.iter2() {
    last = p.0
  }
  let sb = StringBuilder(capacity=last)
  sb.write_view(s[:].clamped_view(start=0, end=last))
  sb.to_string()
}

///|
fn find_substring_forward(
  text : String,
  pattern : String,
  start : Int32,
) -> Int32? {
  let plen = pattern.length()
  if plen == 0 || start < 0 || start > text.length() || plen > text.length() {
    return None
  }
  let end = text.length() - plen
  for i in start..<(end + 1) {
    let mut ok = true
    for j in 0..<plen {
      if text.code_unit_at(i + j) != pattern.code_unit_at(j) {
        ok = false
        break
      }
    }
    if ok {
      return Some(i)
    }
  }
  None
}

///|
fn find_substring_backward(
  text : String,
  pattern : String,
  end_exclusive : Int32,
) -> Int32? {
  let plen = pattern.length()
  if plen == 0 || plen > text.length() {
    return None
  }
  let end = if end_exclusive > text.length() {
    text.length()
  } else {
    end_exclusive
  }
  if end < plen {
    return None
  }
  let mut i = end - plen
  while true {
    let mut ok = true
    for j in 0..<plen {
      if text.code_unit_at(i + j) != pattern.code_unit_at(j) {
        ok = false
        break
      }
    }
    if ok {
      return Some(i)
    }
    if i == 0 {
      break
    }
    i = i - 1
  }
  None
}

///|
fn vi_search(
  editor : @cosmic.Editor,
  query : String,
  forwards : Bool,
) -> @cosmic.Editor {
  if query.length() == 0 {
    return editor
  }
  let cursor = editor.cursor()
  let lines = editor.buffer().lines()
  if lines.length() == 0 {
    return editor
  }
  if forwards {
    for line_i in cursor.line..<lines.length() {
      let text = lines[line_i].text()
      let start = if line_i == cursor.line { cursor.index + 1 } else { 0 }
      match find_substring_forward(text, query, start) {
        None => ()
        Some(index) =>
          return editor.set_cursor(
            @cosmic.Cursor::new_with_affinity(line_i, index, cursor.affinity),
          )
      }
    }
  } else {
    let mut line_i = cursor.line + 1
    while line_i > 0 {
      line_i = line_i - 1
      let text = lines[line_i].text()
      let end = if line_i == cursor.line { cursor.index } else { text.length() }
      match find_substring_backward(text, query, end) {
        None => ()
        Some(index) =>
          return editor.set_cursor(
            @cosmic.Cursor::new_with_affinity(line_i, index, cursor.affinity),
          )
      }
    }
  }
  editor
}

///|
fn vi_find_in_line(
  editor : @cosmic.Editor,
  target : Char,
  forwards : Bool,
  till : Bool,
) -> @cosmic.Editor {
  let cursor = editor.cursor()
  let lines = editor.buffer().lines()
  if cursor.line < 0 || cursor.line >= lines.length() {
    return editor
  }
  let text = lines[cursor.line].text()
  let target_len = target.utf16_len()
  if forwards {
    for p in text.iter2() {
      let idx = p.0
      let ch = p.1
      if idx > cursor.index && ch == target {
        let hit = if till { if idx > 0 { idx - 1 } else { idx } } else { idx }
        return editor.set_cursor(
          @cosmic.Cursor::new_with_affinity(cursor.line, hit, cursor.affinity),
        )
      }
    }
  } else {
    let mut found_opt : Int32? = None
    for p in text.iter2() {
      let idx = p.0
      let ch = p.1
      if idx < cursor.index && ch == target {
        found_opt = Some(idx)
      }
    }
    match found_opt {
      None => ()
      Some(idx) => {
        let hit = if till { idx + target_len } else { idx }
        return editor.set_cursor(
          @cosmic.Cursor::new_with_affinity(cursor.line, hit, cursor.affinity),
        )
      }
    }
  }
  editor
}

///|
fn is_word_char(ch : Char) -> Bool {
  ch.is_ascii_alphabetic() || ch.is_numeric() || ch == '_'
}

///|
fn find_word_bounds(
  text : String,
  cursor_index : Int32,
  with_delims : Bool,
) -> (Int32, Int32)? {
  if cursor_index < 0 || cursor_index >= text.length() {
    return None
  }
  for p in text.iter2() {
    let idx = p.0
    let ch = p.1
    let end = idx + ch.utf16_len()
    if cursor_index < idx || cursor_index >= end || !is_word_char(ch) {
      continue
    }

    let mut start = idx
    let mut stop = end

    let prevs : Array[(Int32, Char)] = []
    for p0 in text.iter2() {
      if p0.0 >= idx {
        break
      }
      prevs.push(p0)
    }
    let mut i = prevs.length()
    while i > 0 {
      i = i - 1
      let p0 = prevs[i]
      if is_word_char(p0.1) {
        start = p0.0
      } else {
        break
      }
    }

    for p0 in text.iter2() {
      if p0.0 < end {
        continue
      }
      if is_word_char(p0.1) {
        stop = p0.0 + p0.1.utf16_len()
      } else {
        break
      }
    }

    if with_delims {
      let mut with_stop = stop
      let mut has_tail_space = false
      for p0 in text.iter2() {
        if p0.0 < stop {
          continue
        }
        if p0.1.is_whitespace() {
          has_tail_space = true
          with_stop = p0.0 + p0.1.utf16_len()
        } else {
          break
        }
      }

      let mut with_start = start
      if !has_tail_space {
        let prev_ws : Array[(Int32, Char)] = []
        for p0 in text.iter2() {
          if p0.0 >= start {
            break
          }
          prev_ws.push(p0)
        }
        let mut j = prev_ws.length()
        while j > 0 {
          j = j - 1
          let p0 = prev_ws[j]
          if p0.1.is_whitespace() {
            with_start = p0.0
          } else {
            break
          }
        }
      }
      start = with_start
      stop = with_stop
    }

    return Some((start, stop))
  }
  None
}

///|
fn vi_select_word_text_object(
  editor : @cosmic.Editor,
  with_delims : Bool,
) -> (@cosmic.Editor, Bool) {
  let cursor = editor.cursor()
  let lines = editor.buffer().lines()
  if cursor.line < 0 || cursor.line >= lines.length() {
    return (editor, false)
  }
  let text = lines[cursor.line].text()
  match find_word_bounds(text, cursor.index, with_delims) {
    None => (editor, false)
    Some((start, end)) => {
      let start_cursor = @cosmic.Cursor::new_with_affinity(
        cursor.line,
        start,
        cursor.affinity,
      )
      let end_cursor = @cosmic.Cursor::new_with_affinity(
        cursor.line,
        end,
        cursor.affinity,
      )
      (editor.set_selection(Normal(start_cursor)).set_cursor(end_cursor), true)
    }
  }
}

///|
fn vi_select_in(
  editor : @cosmic.Editor,
  start_c : Char,
  end_c : Char,
  with_delims : Bool,
) -> (@cosmic.Editor, Bool) {
  let cursor = editor.cursor()
  let lines = editor.buffer().lines()
  if cursor.line < 0 || cursor.line >= lines.length() {
    return (editor, false)
  }

  let mut end_line = cursor.line
  let mut end_index = cursor.index
  let mut starts = 0
  let mut ends = 0
  let mut found_end = false
  while !found_end {
    if end_line < 0 || end_line >= lines.length() {
      break
    }
    let text = lines[end_line].text()
    for p in text.iter2() {
      let i = p.0
      let c = p.1
      if i < end_index {
        continue
      }
      if c == end_c {
        ends = ends + 1
      } else if c == start_c {
        starts = starts + 1
      }
      if ends > starts {
        end_index = if with_delims { i + c.utf16_len() } else { i }
        found_end = true
        break
      }
    }
    if found_end {
      break
    }
    if end_line + 1 < lines.length() {
      end_line = end_line + 1
      end_index = 0
    } else {
      break
    }
  }
  if !found_end {
    return (editor, false)
  }

  let mut start_line = cursor.line
  let mut start_index = cursor.index
  let mut found_start = false
  while !found_start {
    if start_line < 0 || start_line >= lines.length() {
      break
    }
    let text = lines[start_line].text()
    let prevs : Array[(Int32, Char)] = []
    for p in text.iter2() {
      if p.0 >= start_index {
        break
      }
      prevs.push(p)
    }
    let mut i = prevs.length()
    while i > 0 {
      i = i - 1
      let p = prevs[i]
      let c = p.1
      if c == start_c {
        starts = starts + 1
      } else if c == end_c {
        ends = ends + 1
      }
      if starts >= ends {
        start_index = if with_delims { p.0 } else { p.0 + c.utf16_len() }
        found_start = true
        break
      }
    }
    if found_start {
      break
    }
    if start_line > 0 {
      start_line = start_line - 1
      start_index = lines[start_line].text().length()
    } else {
      break
    }
  }
  if !found_start {
    return (editor, false)
  }

  let start_cursor = @cosmic.Cursor::new_with_affinity(
    start_line,
    start_index,
    cursor.affinity,
  )
  let end_cursor = @cosmic.Cursor::new_with_affinity(
    end_line,
    end_index,
    cursor.affinity,
  )
  (editor.set_selection(Normal(start_cursor)).set_cursor(end_cursor), true)
}

///|
fn vi_select_text_object(
  editor : @cosmic.Editor,
  key : Char,
  with_delims : Bool,
) -> (@cosmic.Editor, Bool) {
  if key == 'w' || key == 'W' {
    return vi_select_word_text_object(editor, with_delims)
  }
  if key == '<' || key == '>' {
    return vi_select_in(editor, '<', '>', with_delims)
  }
  if key == '{' || key == '}' {
    return vi_select_in(editor, '{', '}', with_delims)
  }
  if key == '(' || key == ')' {
    return vi_select_in(editor, '(', ')', with_delims)
  }
  if key == '[' || key == ']' {
    return vi_select_in(editor, '[', ']', with_delims)
  }
  if key == '"' {
    return vi_select_in(editor, '"', '"', with_delims)
  }
  if key == '\'' {
    return vi_select_in(editor, '\'', '\'', with_delims)
  }
  if key == '`' {
    return vi_select_in(editor, '`', '`', with_delims)
  }
  (editor, false)
}

///|
fn vi_apply_text_object_operator(
  editor : @cosmic.Editor,
  op : ViOperator,
  key : Char,
  with_delims : Bool,
  register_opt : String?,
) -> (@cosmic.Editor, ViMode, String?, Bool) {
  let selected = vi_select_text_object(editor, key, with_delims)
  if !selected.1 {
    return (editor, Normal, register_opt, false)
  }
  let selected_editor = selected.0
  match op {
    Delete => {
      let deleted = selected_editor.delete_selection()
      (deleted.0, Normal, register_opt, deleted.1)
    }
    Change => {
      let deleted = selected_editor.delete_selection()
      (deleted.0, Insert, register_opt, deleted.1)
    }
    Yank => {
      let register_opt = match selected_editor.copy_selection() {
        None => register_opt
        Some(data) => Some(data)
      }
      (selected_editor.set_selection(None), Normal, register_opt, true)
    }
  }
}

///|
pub struct ViEditor {
  editor : @cosmic.Editor
  mode : ViMode
  pending_operator : ViOperator?
  passthrough : Bool
  history : Array[@cosmic.Change]
  history_index : Int32
  save_pivot_opt : Int32?
  changed : Bool
  search_opt : (String, Bool)?
  search_input_opt : String?
  pending_find_opt : (Bool, Bool)?
  pending_text_object_opt : (ViOperator, Bool)?
  register_opt : String?
}

///|
pub fn ViEditor::new(editor : @cosmic.Editor) -> ViEditor {
  {
    editor,
    mode: Normal,
    pending_operator: None,
    passthrough: false,
    history: [],
    history_index: 0,
    save_pivot_opt: None,
    changed: false,
    search_opt: None,
    search_input_opt: None,
    pending_find_opt: None,
    pending_text_object_opt: None,
    register_opt: None,
  }
}

///|
pub fn ViEditor::editor(self : ViEditor) -> @cosmic.Editor {
  self.editor
}

///|
pub fn ViEditor::mode(self : ViEditor) -> ViMode {
  self.mode
}

///|
pub fn ViEditor::changed(self : ViEditor) -> Bool {
  self.changed
}

///|
pub fn ViEditor::set_changed(self : ViEditor, changed : Bool) -> ViEditor {
  { ..self, changed, }
}

///|
pub fn ViEditor::save_point(self : ViEditor) -> ViEditor {
  { ..self, save_pivot_opt: Some(self.history_index), changed: false, }
}

///|
pub fn ViEditor::set_passthrough(
  self : ViEditor,
  passthrough : Bool,
) -> ViEditor {
  { ..self, passthrough, }
}

///|
pub fn ViEditor::set_editor(
  self : ViEditor,
  editor : @cosmic.Editor,
) -> ViEditor {
  { ..self, editor, }
}

///|
pub fn ViEditor::escape(self : ViEditor) -> ViEditor {
  {
    ..self,
    editor: self.editor.set_selection(None),
    mode: Normal,
    pending_operator: None,
    search_input_opt: None,
    pending_find_opt: None,
    pending_text_object_opt: None,
  }
}

///|
fn vi_eval_changed(history_index : Int32, save_pivot_opt : Int32?) -> Bool {
  match save_pivot_opt {
    Some(pivot) => history_index != pivot
    None => history_index != 0
  }
}

///|
fn ViEditor::push_change(self : ViEditor, change : @cosmic.Change) -> ViEditor {
  let history : Array[@cosmic.Change] = []
  for i in 0..<self.history_index {
    history.push(self.history[i])
  }
  history.push(change)
  let history_index = history.length()
  {
    ..self,
    history,
    history_index,
    changed: vi_eval_changed(history_index, self.save_pivot_opt),
  }
}

///|
fn ViEditor::finalize_change(self : ViEditor) -> ViEditor {
  let finished = self.editor.finish_change()
  let editor = finished.0
  let with_editor = ViEditor::{ ..self, editor, }
  match finished.1 {
    None => with_editor
    Some(change) =>
      if change.items.length() == 0 {
        with_editor
      } else {
        with_editor.push_change(change)
      }
  }
}

///|
fn ViEditor::feed_char_inner(self : ViEditor, key : Char) -> ViEditor {
  match self.search_input_opt {
    None => ()
    Some(query) =>
      if key == '\n' {
        let editor = vi_search(self.editor, query, true)
        return {
          ..self,
          editor,
          mode: Normal,
          search_opt: Some((query, true)),
          search_input_opt: None,
        }
      } else if key == '\u{08}' || key == '\u{7F}' {
        return { ..self, search_input_opt: Some(string_pop_last_char(query)), }
      } else {
        return {
          ..self,
          mode: Search,
          search_input_opt: Some(string_append_char(query, key)),
        }
      }
  }

  match self.pending_find_opt {
    None => ()
    Some((forwards, till)) =>
      return {
        ..self,
        editor: vi_find_in_line(self.editor, key, forwards, till),
        pending_find_opt: None,
      }
  }

  match self.pending_text_object_opt {
    None => ()
    Some((op, with_delims)) => {
      let applied = vi_apply_text_object_operator(
        self.editor,
        op,
        key,
        with_delims,
        self.register_opt,
      )
      return {
        ..self,
        editor: applied.0,
        mode: applied.1,
        register_opt: applied.2,
        pending_operator: None,
        pending_text_object_opt: None,
      }
    }
  }

  if self.passthrough {
    if key == '\n' {
      return { ..self, editor: self.editor.action(Enter), }
    }
    return { ..self, editor: self.editor.action(Insert(key)), }
  }
  match self.mode {
    Insert =>
      if key == '\n' {
        { ..self, editor: self.editor.action(Enter), }
      } else {
        { ..self, editor: self.editor.action(Insert(key)), }
      }
    Visual | VisualLine => {
      if key == 'v' && self.mode is Visual {
        return self.escape()
      }
      if key == 'V' && self.mode is VisualLine {
        return self.escape()
      }
      match vi_motion_for_key(key) {
        None => self
        Some(motion) => { ..self, editor: self.editor.action(Motion(motion)), }
      }
    }
    Search => self
    Normal =>
      match self.pending_operator {
        Some(Delete) =>
          if key == 'i' {
            {
              ..self,
              pending_operator: None,
              pending_text_object_opt: Some((Delete, false)),
            }
          } else if key == 'a' {
            {
              ..self,
              pending_operator: None,
              pending_text_object_opt: Some((Delete, true)),
            }
          } else if key == 'd' {
            {
              ..self,
              editor: vi_delete_current_line(self.editor),
              pending_operator: None,
            }
          } else {
            let after_op = ViEditor::{ ..self, pending_operator: None, }
            match vi_motion_for_key(key) {
              None => after_op
              Some(motion) =>
                {
                  ..after_op,
                  editor: after_op.editor.action(Motion(motion)).action(Delete),
                }
            }
          }
        Some(Change) =>
          if key == 'i' {
            {
              ..self,
              pending_operator: None,
              pending_text_object_opt: Some((Change, false)),
            }
          } else if key == 'a' {
            {
              ..self,
              pending_operator: None,
              pending_text_object_opt: Some((Change, true)),
            }
          } else if key == 'c' {
            {
              ..self,
              editor: vi_delete_current_line(self.editor),
              mode: Insert,
              pending_operator: None,
            }
          } else {
            let after_op = ViEditor::{ ..self, pending_operator: None, }
            match vi_motion_for_key(key) {
              None => after_op
              Some(motion) =>
                {
                  ..after_op,
                  editor: after_op.editor.action(Motion(motion)).action(Delete),
                  mode: Insert,
                }
            }
          }
        Some(Yank) =>
          if key == 'i' {
            {
              ..self,
              pending_operator: None,
              pending_text_object_opt: Some((Yank, false)),
            }
          } else if key == 'a' {
            {
              ..self,
              pending_operator: None,
              pending_text_object_opt: Some((Yank, true)),
            }
          } else if key == 'y' {
            let register_opt = vi_copy_current_line(self.editor)
            { ..self, pending_operator: None, register_opt, }
          } else {
            { ..self, pending_operator: None, }
          }
        None =>
          if key == 'i' {
            { ..self, mode: Insert, }
          } else if key == 'a' {
            { ..self, editor: self.editor.action(Motion(Right)), mode: Insert, }
          } else if key == 'v' {
            let mode = Visual
            {
              ..self,
              mode,
              editor: vi_with_visual_selection(self.editor, mode),
            }
          } else if key == 'V' {
            let mode = VisualLine
            {
              ..self,
              mode,
              editor: vi_with_visual_selection(self.editor, mode),
            }
          } else if key == 'x' {
            { ..self, editor: self.editor.action(Delete), }
          } else if key == '/' {
            { ..self, mode: Search, search_input_opt: Some(""), }
          } else if key == 'n' {
            match self.search_opt {
              None => self
              Some((query, forwards)) =>
                { ..self, editor: vi_search(self.editor, query, forwards), }
            }
          } else if key == 'N' {
            match self.search_opt {
              None => self
              Some((query, forwards)) =>
                { ..self, editor: vi_search(self.editor, query, !forwards), }
            }
          } else if key == 'f' {
            { ..self, pending_find_opt: Some((true, false)), }
          } else if key == 'F' {
            { ..self, pending_find_opt: Some((false, false)), }
          } else if key == 't' {
            { ..self, pending_find_opt: Some((true, true)), }
          } else if key == 'T' {
            { ..self, pending_find_opt: Some((false, true)), }
          } else if key == 'p' {
            match self.register_opt {
              None => self
              Some(data) =>
                { ..self, editor: self.editor.insert_string(data, None), }
            }
          } else if key == 'd' {
            { ..self, pending_operator: Some(Delete), }
          } else if key == 'c' {
            { ..self, pending_operator: Some(Change), }
          } else if key == 'y' {
            { ..self, pending_operator: Some(Yank), }
          } else {
            match vi_motion_for_key(key) {
              None => self
              Some(motion) =>
                { ..self, editor: self.editor.action(Motion(motion)), }
            }
          }
      }
  }
}

///|
pub fn ViEditor::feed_char(self : ViEditor, key : Char) -> ViEditor {
  if key == '\u{1B}' {
    return self.escape()
  }
  let started = ViEditor::{ ..self, editor: self.editor.start_change(), }
  started.feed_char_inner(key).finalize_change()
}

///|
pub fn ViEditor::undo(self : ViEditor) -> ViEditor {
  if self.history_index == 0 {
    return self
  }
  let change = self.history[self.history_index - 1].reverse()
  let applied = self.editor.apply_change(change)
  if !applied.1 {
    return self
  }
  let history_index = self.history_index - 1
  {
    ..self,
    editor: applied.0,
    history_index,
    changed: vi_eval_changed(history_index, self.save_pivot_opt),
    mode: Normal,
    pending_operator: None,
    pending_text_object_opt: None,
  }
}

///|
pub fn ViEditor::redo(self : ViEditor) -> ViEditor {
  if self.history_index >= self.history.length() {
    return self
  }
  let change = self.history[self.history_index]
  let applied = self.editor.apply_change(change)
  if !applied.1 {
    return self
  }
  let history_index = self.history_index + 1
  {
    ..self,
    editor: applied.0,
    history_index,
    changed: vi_eval_changed(history_index, self.save_pivot_opt),
    mode: Normal,
    pending_operator: None,
    pending_text_object_opt: None,
  }
}

///|
pub fn ViEditor::feed_string(self : ViEditor, keys : String) -> ViEditor {
  let mut out = self
  for key in keys {
    out = out.feed_char(key)
  }
  out
}
