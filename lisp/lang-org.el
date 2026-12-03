;;; lang-org.el --- Org：笔记、日程、收集 -*- lexical-binding: t -*-
;;; Commentary:
;; 两个目录（都在 local.el 里可改）：
;;   zk/notes-directory  ~/notes/  长期笔记，用 denote 管理（每条笔记一个 .org 文件）
;;   zk/org-directory    ~/notes/org/  日程、待办、收集箱（inbox.org）、学习计时（study.org）
;; 整个 ~/notes 是一个私有 git 仓库，两台机器之间同步（见 tool-notes.el）。
;;
;; 快捷键（全局）：
;;   C-c c      快速记一条：t 待办  i 想法  r 摘录  l 实验日志  s 截止日期
;;   C-c a      日程与待办
;;   C-c n n    新建笔记          C-c n f   打开/搜索笔记
;;   C-c n l    插入指向另一条笔记的链接   C-c n b  哪些笔记链接到这里
;;   C-c n s    全文搜索笔记       C-c n r   给当前笔记改名/改标签
;;   C-c n j    今天的日记
;; Org 文件里：
;;   TAB / S-TAB  折叠           M-←/→  升降标题级别
;;   C-c C-t     切换 TODO 状态   C-c C-s  安排日期    C-c C-d  截止日期
;;   C-c C-,     插入代码块等      C-c '    在独立窗口里编辑代码块
;;; Code:

(use-package org
  :ensure nil
  :bind (("C-c c" . org-capture)
         ("C-c a" . org-agenda)
         ("C-c l" . org-store-link))
  :init
  (setq org-directory zk/org-directory
        org-default-notes-file (expand-file-name "inbox.org" zk/org-directory)
        org-agenda-files (list zk/org-directory))
  (make-directory zk/org-directory t)
  :config
  ;; 外观
  (setq org-startup-indented t
        org-startup-folded 'content
        org-hide-emphasis-markers t
        org-pretty-entities t
        org-ellipsis " ▾"
        org-image-actual-width '(600)
        org-startup-with-inline-images t
        org-fontify-quote-and-verse-blocks t
        org-src-fontify-natively t
        org-src-tab-acts-natively t
        org-src-preserve-indentation t
        org-edit-src-content-indentation 0
        org-return-follows-link t
        org-cycle-separator-lines 1
        org-blank-before-new-entry '((heading . auto) (plain-list-item . auto)))

  ;; 待办状态：括号里是快捷键；! 记录时间，@ 记录备注
  (setq org-todo-keywords
        '((sequence "TODO(t)" "NEXT(n)" "WAIT(w@/!)" "|" "DONE(d!)" "CANCELLED(c@)"))
        org-log-done 'time
        org-log-into-drawer t)

  ;; 收集模板：C-c c 后按对应字母
  (setq org-capture-templates
        `(("t" "待办" entry (file "inbox.org")
           "* TODO %?\n:PROPERTIES:\n:CREATED: %U\n:END:\n" :empty-lines 1)
          ("i" "想法 / 随手记" entry (file "inbox.org")
           "* %?\n%U\n" :empty-lines 1)
          ("r" "读书 / 论文摘录（带出处链接）" entry (file "reading.org")
           "* %?\n%U\n来源：%a\n\n#+begin_quote\n%i\n#+end_quote\n" :empty-lines 1)
          ("l" "实验日志：追加今天的记录（从代码里按会带上代码位置）" entry
           (function zk/capture-lab-target)
           "** %<%Y-%m-%d %a> %?\n- 做了什么：\n- 卡在哪：\n- 怎么解决：\n- 代码位置：%a\n"
           :empty-lines 1)
          ("s" "课程 / 作业截止" entry (file "school.org")
           "* TODO %?\nDEADLINE: %^t\n" :empty-lines 1)))

  ;; 日程视图
  (setq org-agenda-span 'week
        org-agenda-start-on-weekday 1
        org-agenda-skip-scheduled-if-done t
        org-agenda-skip-deadline-if-done t
        org-agenda-window-setup 'current-window)

  ;; 代码块可执行：C / C++ / shell / python / elisp
  (org-babel-do-load-languages
   'org-babel-load-languages
   '((emacs-lisp . t) (C . t) (shell . t) (python . t)))
  (setq org-confirm-babel-evaluate nil)

  ;; 写作时：按词换行
  (add-hook 'org-mode-hook #'visual-line-mode))

;; 让 Org 好看：标题圆点、表格、标签、代码块
(use-package org-modern
  :hook ((org-mode . org-modern-mode)
         (org-agenda-finalize . org-modern-agenda))
  :init
  (setq org-modern-star 'replace
        org-modern-table t
        org-modern-block-fringe 6))

;; *粗体* 等标记平时隐藏，光标移上去才显示
(use-package org-appear
  :hook (org-mode . org-appear-mode)
  :init
  (setq org-appear-autolinks t
        org-appear-autosubmarkers t))

;;; 笔记：denote（纯文本文件，文件名自带日期和标签，不需要数据库）
(use-package denote
  :bind (("C-c n n" . denote)
         ("C-c n f" . denote-open-or-create)
         ("C-c n l" . denote-link)
         ("C-c n b" . denote-backlinks)
         ("C-c n r" . denote-rename-file)
         ("C-c n s" . zk/notes-search)
         ("C-c n d" . (lambda () (interactive) (dired zk/notes-directory))))
  :hook (dired-mode . (lambda ()
                        (when (fboundp 'denote-dired-mode-in-directories)
                          (denote-dired-mode-in-directories))))
  :init
  (setq denote-directory zk/notes-directory
        denote-file-type 'org
        denote-known-keywords '("os" "systems" "cpp" "algo" "greek" "paper" "course" "idea")
        denote-infer-keywords t
        denote-sort-keywords t
        denote-dired-directories (list zk/notes-directory))
  (make-directory zk/notes-directory t)
  :config
  (denote-rename-buffer-mode 1))

(defun zk/notes-search ()
  "在笔记目录里全文搜索。"
  (interactive)
  (consult-ripgrep zk/notes-directory))

;;; 日记：每天一个文件，放在笔记目录的 journal/ 下
(use-package denote-journal
  :bind ("C-c n j" . denote-journal-new-or-existing-entry)
  :init
  (setq denote-journal-directory (expand-file-name "journal" zk/notes-directory)
        denote-journal-keyword "journal"))

(provide 'lang-org)
;;; lang-org.el ends here
