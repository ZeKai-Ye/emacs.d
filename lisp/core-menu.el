;;; core-menu.el --- 菜单面板：记不住快捷键时看着按 -*- lexical-binding: t -*-
;;; Commentary:
;; 只需要记一个键：C-c m（或 F9），打开总菜单。
;; 各个前缀键按下后都会弹出带中文说明的面板（字母和以前一样，记得的可以直接连按）：
;;   C-c n   笔记       C-c r   写代码（C/C++）   C-c x   xv6 实验
;;   C-c s   系统工具   C-c m / F9  总菜单（含快捷键速查表）
;; 面板里按 C-g 或 q 退出。
;;; Code:

(require 'transient)

;; 有些命令所在的库在用到之前不会加载，transient 遇到这种命令会整个菜单打不开。
;; 这里给它们包一层：先加载对应的库，再执行。
(defmacro zk/menu-lazy (name feature command doc)
  `(defun ,name ()
     ,doc
     (interactive)
     (require ',feature)
     (call-interactively #',command)))

(zk/menu-lazy zk/noter               org-noter org-noter                 "边读 PDF 边记（org-noter）。")
(zk/menu-lazy zk/clock-out           org-clock org-clock-out             "停止学习计时。")
(zk/menu-lazy zk/code-rename         eglot     eglot-rename              "重命名符号（需要 clangd 已连上）。")
(zk/menu-lazy zk/code-actions        eglot     eglot-code-actions        "代码动作 / 自动修复。")
(zk/menu-lazy zk/code-format         eglot     eglot-format              "格式化。")
(zk/menu-lazy zk/code-implementation eglot     eglot-find-implementation "跳到实现。")

(defun zk/keys-cheatsheet ()
  "打开快捷键速查表（README 里的表格）。"
  (interactive)
  (let ((readme (expand-file-name "README.org" user-emacs-directory)))
    (find-file-other-window readme)
    (goto-char (point-min))
    (when (re-search-forward "^\\* .*常用快捷键" nil t)
      (org-fold-show-subtree)
      (recenter 0))
    (read-only-mode 1)))

;;; 笔记 C-c n
(transient-define-prefix zk/menu-notes ()
  "笔记"
  [["新建"
    ("n" "普通笔记" denote)
    ("B" "读书 / 教材笔记" zk/note-book)
    ("L" "实验 / 代码日志" zk/note-lab)
    ("k" "概念卡片" zk/note-concept)
    ("j" "今天的日记" denote-journal-new-or-existing-entry)]
   ["查找与链接"
    ("f" "打开 / 找笔记" denote-open-or-create)
    ("s" "全文搜索" zk/notes-search)
    ("l" "插入笔记链接" denote-link)
    ("b" "哪些笔记链到这里" denote-backlinks)
    ("r" "改名 / 改标签" denote-rename-file)
    ("d" "笔记目录" zk/notes-dired)]
   ["学习与复盘"
    ("t" "开始计时" zk/study-clock-in)
    ("T" "停止计时" zk/clock-out)
    ("w" "本周复盘" zk/weekly-review)
    ("W" "复制本周记录" zk/weekly-copy-row)]
   ["其他"
    ("c" "快速记录 (C-c c)" org-capture)
    ("a" "日程 (C-c a)" org-agenda)
    ("o" "边读 PDF 边记" zk/noter)
    ("S" "同步笔记" zk/notes-sync)
    ("P" "发布到博客" zk/blog-publish)]])

(defun zk/notes-dired ()
  "打开笔记目录。"
  (interactive)
  (dired zk/notes-directory))

;;; 写代码 C-c r（C/C++ 缓冲区里）
(transient-define-prefix zk/menu-code ()
  "写代码"
  [["跳转"
    ("." "跳到定义 (M-.)" xref-find-definitions)
    ("?" "查所有引用 (M-?)" xref-find-references)
    ("," "跳回去 (M-,)" xref-go-back)
    ("i" "跳到实现" zk/code-implementation)
    ("o" "头文件 ⇄ 源文件" ff-find-other-file)]
   ["修改"
    ("r" "重命名符号" zk/code-rename)
    ("a" "代码动作 / 自动修复" zk/code-actions)
    ("f" "格式化" zk/code-format)]
   ["编译与调试"
    ("5" "编译运行 (F5)" zk/c-compile)
    ("6" "重新编译 (F6)" recompile)
    ("g" "gdb 调试" zk/c-gdb)
    ("e" "列出所有报错" consult-flymake)]
   ["文档与项目"
    ("d" "当前符号的文档" eldoc-doc-buffer)
    ("D" "查 devdocs" devdocs-lookup)
    ("m" "man 手册" man)
    ("s" "看汇编 (rmsbolt)" rmsbolt)
    ("c" "生成 compile_commands" zk/c-create-compile-commands)]])

;;; xv6 C-c x（xv6 项目里）
(transient-define-prefix zk/menu-xv6 ()
  "xv6 实验"
  [["运行"
    ("q" "启动 xv6 (make qemu)" zk/xv6-qemu)
    ("d" "调试内核 (qemu-gdb + gdb)" zk/xv6-debug)
    ("k" "关掉 xv6" zk/xv6-kill)]
   ["检查"
    ("t" "评分 (make grade)" zk/xv6-grade)
    ("5" "只编译 (F5)" compile)]
   ["其他"
    ("c" "重新生成 compile_commands" zk/c-create-compile-commands)
    ("b" "xv6 讲义" zk/xv6-book)
    ("l" "记一条实验日志" zk/capture-lab)
    ("r" "写代码菜单" zk/menu-code)]])

(defun zk/capture-lab ()
  "追加一条实验日志（= C-c c l）。"
  (interactive)
  (org-capture nil "l"))

;;; 系统工具 C-c s
(transient-define-prefix zk/menu-systems ()
  "系统工具"
  [["查资料"
    ("m" "man 手册" man)
    ("D" "devdocs" devdocs-lookup)
    ("i" "Info 手册（gdb、glibc…）" info)]
   ["看底层"
    ("a" "C 代码对照汇编 (rmsbolt)" rmsbolt)
    ("h" "十六进制看文件" hexl-find-file)]
   ["终端与远程"
    ("t" "终端 (C-c t)" vterm)
    ("p" "在项目根目录开终端" zk/project-vterm)
    ("f" "打开远程文件 /ssh:…" zk/find-remote-file)]])

(defun zk/find-remote-file ()
  "通过 TRAMP 打开远程主机上的文件。"
  (interactive)
  (find-file (read-file-name "远程文件：" "/ssh:")))

;;; 总菜单 C-c SPC
(transient-define-prefix zk/menu ()
  "总菜单"
  [["子菜单"
    ("n" "笔记 (C-c n)" zk/menu-notes)
    ("r" "写代码 (C-c r)" zk/menu-code)
    ("x" "xv6 实验 (C-c x)" zk/menu-xv6)
    ("s" "系统工具 (C-c s)" zk/menu-systems)]
   ["找东西"
    ("b" "切换缓冲区 / 最近文件 (C-x b)" consult-buffer)
    ("f" "项目里找文件 (C-x p f)" project-find-file)
    ("g" "项目里搜索 (M-s r)" consult-ripgrep)
    ("p" "切换项目 (C-x p p)" project-switch-project)
    ("i" "跳到函数 / 标题 (M-g i)" consult-imenu)]
   ["界面与工具"
    ("e" "文件树 (F8)" treemacs)
    ("z" "专注写作 (C-c z)" olivetti-mode)
    ("G" "git (C-x g)" magit-status)
    ("t" "终端 (C-c t)" vterm)
    ("\\" "中 / 英切换 (C-\\)" toggle-input-method)]
   ["帮助"
    ("?" "快捷键速查表" zk/keys-cheatsheet)
    ("k" "这个键是干什么的" describe-key)
    ("B" "当前所有快捷键" embark-bindings)]])

(global-set-key (kbd "C-c m") #'zk/menu)
(global-set-key (kbd "<f9>") #'zk/menu)
(global-set-key (kbd "C-c n") #'zk/menu-notes)
(global-set-key (kbd "C-c s") #'zk/menu-systems)

(provide 'core-menu)
;;; core-menu.el ends here
