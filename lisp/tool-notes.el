;;; tool-notes.el --- 笔记工作流：模板、周复盘、学习计时、同步、发布博客 -*- lexical-binding: t -*-
;;; Commentary:
;; 笔记都在 ~/notes（一个私有 git 仓库，WSL 和 Mint 之间同步）：
;;   ~/notes/*.org          denote 笔记（文件名自带日期和标签）
;;   ~/notes/journal/       每日日记（C-c n j）
;;   ~/notes/weekly/        每周复盘（C-c n w）
;;   ~/notes/org/           待办、日程、学习计时（inbox.org、study.org）
;;
;; 三种笔记（C-c n 前缀）：
;;   C-c n B   读书 / 教材笔记（OSTEP、CS:APP、xv6 讲义…），可关联 PDF，
;;             在笔记里 C-c n o 打开 org-noter：左边 PDF、右边笔记，按 i 在当前页记一条
;;   C-c n L   实验 / 代码学习日志（一个 lab 或一个项目一篇）
;;             之后在任何地方 C-c c l 追加一条当天的记录（从代码里按，会自动带上代码位置链接）
;;   C-c n k   概念卡片（一个概念一篇：页表、inode、trap…），用 C-c n l 互相链接
;;
;; 学习计时与周复盘：
;;   C-c n t   开始计时（选 xv6 / erofs / OSTEP / 课程 等），C-c n T 停止
;;   C-c n w   打开本周复盘：自动汇总本周学习时长、完成的待办、实验日志、日记
;;   C-c n W   把本周复盘整理成一行，复制到剪贴板，粘贴进学习计划文档的每周记录表
;;
;; 同步与发布：
;;   C-c n S   同步笔记仓库（提交 + 拉取 + 推送）；启动时自动拉取，退出时自动提交推送
;;   C-c n P   把当前笔记发布成博客文章（导出到 tasty-transit 的 src/content/blog/）
;;; Code:

(require 'cl-lib)
(require 'subr-x)

(defvar zk/denote-meta-keywords '("book" "lab" "concept" "journal")
  "表示笔记类型的标签；发布博客时不作为文章标签。")

;;; ---------------------------------------------------------------------------
;;; 三种笔记模板

(with-eval-after-load 'denote
  (setq denote-templates
        `((book . ,(concat "* 概览\n- 作者 / 版本：\n- 为什么读：\n- 计划读完：\n\n"
                           "* 章节笔记\n\n"
                           "* 疑问\n\n"
                           "* 读完后的总结\n"))
          (lab . ,(concat "* 目标\n- 要做什么：\n- 参考：\n\n"
                          "* 日志\n\n"
                          "* 总结\n- 学到了什么：\n- 下次会怎么做：\n"))
          (concept . ,(concat "* 一句话\n\n"
                              "* 为什么需要它\n\n"
                              "* 怎么工作\n\n"
                              "* 在代码里\n"
                              "（xv6 / Linux / erofs 中的位置，C-c l 存链接、C-c C-l 插入）\n\n"
                              "* 相关概念\n")))))

(defun zk/note--create (type title keywords)
  "用 denote 新建 TYPE 类型的笔记。"
  (require 'denote)
  (denote title (delete-dups (cons (symbol-name type) keywords)) 'org nil nil type))

(defun zk/note--read-keywords (prompt)
  (require 'denote)
  (denote-keywords-prompt prompt))

(defun zk/note-book (title pdf)
  "新建读书 / 教材笔记；PDF 可选，选了之后可以用 org-noter 对照着记。"
  (interactive
   (list (read-string "书名 / 教材名：")
         (let ((f (read-file-name "对应的 PDF（直接回车跳过）：" nil "" nil)))
           (and (not (string-empty-p f)) (file-exists-p f) (expand-file-name f)))))
  (zk/note--create 'book title (zk/note--read-keywords "主题标签（如 os、systems）："))
  (when pdf
    (save-excursion
      (goto-char (point-min))
      (when (re-search-forward "^\\* 章节笔记" nil t)
        (org-entry-put nil "NOTER_DOCUMENT" pdf))))
  (save-buffer))

(defun zk/note-lab (title)
  "新建实验 / 代码学习日志。"
  (interactive (list (read-string "实验 / 项目名（如 xv6 util lab）：")))
  (zk/note--create 'lab title (zk/note--read-keywords "主题标签（如 xv6、erofs）："))
  (save-buffer))

(defun zk/note-concept (title)
  "新建概念卡片。"
  (interactive (list (read-string "概念：")))
  (zk/note--create 'concept title (zk/note--read-keywords "主题标签："))
  (save-buffer))

;;; 实验日志：C-c c l 追加一条当天的记录

(defun zk/note--files-with-keyword (kw)
  (require 'denote)
  (sort (seq-filter (lambda (f) (string-match-p (concat "_" kw "\\b") (file-name-nondirectory f)))
                    (denote-directory-files))
        (lambda (a b) (time-less-p (file-attribute-modification-time (file-attributes b))
                                   (file-attribute-modification-time (file-attributes a))))))

(defun zk/capture-lab-target ()
  "选择要追加记录的实验日志（默认最近改过的那篇），定位到「日志」标题下。"
  (let* ((files (or (zk/note--files-with-keyword "lab")
                    (user-error "还没有实验日志，先 C-c n L 新建一篇")))
         (names (mapcar (lambda (f) (cons (denote-retrieve-title-or-filename f 'org) f)) files))
         (choice (completing-read "追加到哪篇实验日志：" names nil t nil nil (caar names)))
         (file (cdr (assoc choice names))))
    (set-buffer (find-file-noselect file))
    (widen)
    (goto-char (point-min))
    (unless (re-search-forward "^\\* 日志" nil t)
      (goto-char (point-max))
      (insert "\n* 日志\n"))))

;;; ---------------------------------------------------------------------------
;;; 学习计时（数据进入周复盘的"投入时间"）

(defun zk/study-file () (expand-file-name "study.org" zk/org-directory))

(defun zk/study-clock-in ()
  "选一个学习项目开始计时。项目就是 study.org 里的一级标题，可以自己增删。"
  (interactive)
  (let* ((buf (find-file-noselect (zk/study-file)))
         (heads (with-current-buffer buf
                  (org-map-entries (lambda () (cons (org-get-heading t t t t) (point)))
                                   "LEVEL=1-TODO=\"TODO\""))))
    (unless heads (user-error "study.org 里还没有学习项目标题"))
    (let ((pos (cdr (assoc (completing-read "开始学习：" heads nil t) heads))))
      (with-current-buffer buf
        (goto-char pos)
        (org-clock-in))
      (message "开始计时，C-c n T 停止"))))

(defun zk/week-range (&optional time)
  "TIME 所在 ISO 周的 (周一 0 点 . 下周一 0 点)。"
  (let* ((time (or time (current-time)))
         (dow (string-to-number (format-time-string "%u" time))) ; 1=周一
         (monday (decode-time (time-subtract time (days-to-time (1- dow)))))
         (start (encode-time 0 0 0 (nth 3 monday) (nth 4 monday) (nth 5 monday))))
    (cons start (time-add start (days-to-time 7)))))

(defun zk/study-minutes (start end)
  "START 到 END 之间，日程文件里记录的学习时长（分钟）。"
  (require 'org-clock)
  (cl-loop for f in (org-agenda-files)
           sum (with-current-buffer (find-file-noselect f)
                 (org-clock-sum start end)
                 (or org-clock-file-total-minutes 0))))

;;; ---------------------------------------------------------------------------
;;; 周复盘

(defun zk/weekly-file (&optional time)
  (expand-file-name (format-time-string "weekly/%G-W%V.org" time) zk/notes-directory))

(defun zk/weekly--done-tasks (start end)
  "本周完成（CLOSED 在范围内）的待办。"
  (let (items)
    (dolist (f (org-agenda-files))
      (with-current-buffer (find-file-noselect f)
        (org-map-entries
         (lambda ()
           (when-let* ((closed (org-entry-get nil "CLOSED"))
                       (tm (org-time-string-to-time closed)))
             (when (and (not (time-less-p tm start)) (time-less-p tm end))
               (push (format "- %s（%s）" (org-get-heading t t t t) (file-name-base f)) items))))
         "TODO=\"DONE\"")))
    (nreverse items)))

(defun zk/weekly--lab-entries (start end)
  "本周写过记录的实验日志。"
  (let (items)
    (dolist (f (zk/note--files-with-keyword "lab"))
      (with-current-buffer (find-file-noselect f)
        (save-excursion
          (goto-char (point-min))
          (let ((n 0))
            (while (re-search-forward "^\\*\\* \\([0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}\\)" nil t)
              (let* ((ds (match-string 1))
                     (tm (encode-time 0 0 12 (string-to-number (substring ds 8 10))
                                      (string-to-number (substring ds 5 7))
                                      (string-to-number (substring ds 0 4)))))
                (when (and (not (time-less-p tm start)) (time-less-p tm end))
                  (cl-incf n))))
            (when (> n 0)
              (push (format "- [[file:%s][%s]]：%d 条记录"
                            (file-relative-name f (file-name-directory (zk/weekly-file)))
                            (denote-retrieve-title-or-filename f 'org) n)
                    items))))))
    (nreverse items)))

(defun zk/weekly--journals (start end)
  (let ((dir (expand-file-name "journal" zk/notes-directory)) items)
    (when (file-directory-p dir)
      (dolist (f (directory-files dir t "\\`[0-9]\\{8\\}T.*\\.org\\'"))
        (let* ((d (file-name-nondirectory f))
               (tm (encode-time 0 0 12 (string-to-number (substring d 6 8))
                                (string-to-number (substring d 4 6))
                                (string-to-number (substring d 0 4)))))
          (when (and (not (time-less-p tm start)) (time-less-p tm end))
            (push (format "- [[file:%s][%s]]"
                          (file-relative-name f (file-name-directory (zk/weekly-file)))
                          (format-time-string "%m-%d %a" tm))
                  items)))))
    (nreverse items)))

(defun zk/weekly--replace-section (heading lines)
  "把 HEADING 下标记为自动生成的内容换成 LINES。"
  (save-excursion
    (goto-char (point-min))
    (when (re-search-forward (concat "^\\* " (regexp-quote heading)) nil t)
      (forward-line 1)
      (let ((beg (point))
            (end (save-excursion (if (re-search-forward "^\\* " nil t) (line-beginning-position) (point-max)))))
        (delete-region beg end)
        (insert (if lines (string-join lines "\n") "- （无）") "\n\n")))))

(defun zk/weekly-review ()
  "打开（或新建）本周复盘，并刷新自动汇总的部分。"
  (interactive)
  (let* ((range (zk/week-range))
         (start (car range)) (end (cdr range))
         (file (zk/weekly-file)))
    (make-directory (file-name-directory file) t)
    (find-file file)
    (when (= (buffer-size) 0)
      (insert (format "#+title: 周复盘 %s（%s – %s）\n#+filetags: :weekly:\n\n"
                      (format-time-string "%G-W%V")
                      (format-time-string "%m-%d" start)
                      (format-time-string "%m-%d" (time-subtract end 1)))
              "* 本周数据\n- 周起始日：" (format-time-string "%Y-%m-%d" start) "\n"
              "- 阶段：一\n- 投入（小时）：\n- 状态：正常（正常 / 低于一半 / 暂停）\n\n"
              "* 完成了什么\n\n"
              "* 卡在哪\n\n"
              "* 下周最重要的一件事\n\n"
              "* 自动汇总（每次打开会刷新，不要在这里手写）\n"
              "** 完成的待办\n\n** 实验日志\n\n** 日记\n\n"))
    ;; 刷新自动部分
    (let ((hours (/ (zk/study-minutes start end) 60.0)))
      (save-excursion
        (goto-char (point-min))
        (when (re-search-forward "^- 投入（小时）：.*$" nil t)
          (replace-match (format "- 投入（小时）：%.1f" hours) t t))))
    (zk/weekly--replace-section "完成的待办" (zk/weekly--done-tasks start end))
    (zk/weekly--replace-section "实验日志" (zk/weekly--lab-entries start end))
    (zk/weekly--replace-section "日记" (zk/weekly--journals start end))
    (save-buffer)
    (goto-char (point-min))
    (re-search-forward "^\\* 完成了什么" nil t)
    (forward-line 1)))

(defun zk/weekly--section-text (heading)
  "HEADING 小节的内容压成一行（多条用；隔开）。"
  (save-excursion
    (goto-char (point-min))
    (if (re-search-forward (concat "^\\* " (regexp-quote heading) ".*\n") nil t)
        (let* ((beg (point))
               (end (save-excursion (if (re-search-forward "^\\* " nil t) (line-beginning-position) (point-max))))
               (lines (split-string (buffer-substring-no-properties beg end) "\n" t "[ \t]*-?[ \t]*")))
          (string-join lines "；"))
      "")))

(defun zk/weekly--field (name)
  (save-excursion
    (goto-char (point-min))
    (if (re-search-forward (concat "^- " (regexp-quote name) "：\\(.*\\)$") nil t)
        (string-trim (replace-regexp-in-string "（.*）" "" (match-string 1)))
      "")))

(defun zk/weekly-copy-row ()
  "把本周复盘整理成一行（Tab 分隔，对应学习计划的每周记录表），复制到剪贴板。"
  (interactive)
  (unless (string-match-p "/weekly/" (or buffer-file-name ""))
    (zk/weekly-review))
  (let ((row (string-join
              (list (zk/weekly--field "周起始日")
                    (zk/weekly--field "阶段")
                    (zk/weekly--field "投入（小时）")
                    (zk/weekly--section-text "完成了什么")
                    (zk/weekly--section-text "卡在哪")
                    (zk/weekly--section-text "下周最重要的一件事")
                    (zk/weekly--field "状态"))
              "\t")))
    (kill-new row)
    (message "已复制本周记录：%s" (replace-regexp-in-string "\t" " | " row))))

;;; ---------------------------------------------------------------------------
;;; 笔记仓库同步（WSL ↔ Mint）

(defun zk/notes--git (args &optional sync)
  "在笔记目录里运行 git 命令串 ARGS。SYNC 非 nil 时同步执行（最多 20 秒）。"
  (let ((default-directory zk/notes-directory)
        (cmd (concat "timeout 20 sh -c " (shell-quote-argument args))))
    (when (file-directory-p (expand-file-name ".git" zk/notes-directory))
      (if sync
          (call-process-shell-command cmd nil nil)
        (let ((proc (start-process-shell-command "notes-sync" " *notes-sync*" cmd)))
          (set-process-sentinel
           proc (lambda (p _)
                  (when (memq (process-status p) '(exit signal))
                    (message "笔记同步%s" (if (zerop (process-exit-status p)) "完成" "失败，见 *notes-sync* 缓冲区"))))))))))

(defconst zk/notes--commit
  "git add -A && (git diff --cached --quiet || git commit -q -m \"sync: $(hostname) $(date '+%F %T')\")")

(defun zk/notes-sync ()
  "提交本机改动，拉取另一台机器的改动，再推送。"
  (interactive)
  (save-some-buffers t (lambda () (and buffer-file-name
                                       (file-in-directory-p buffer-file-name zk/notes-directory))))
  (zk/notes--git (concat zk/notes--commit " ; git pull -q --rebase --autostash && git push -q"))
  (message "正在同步笔记…"))

;; 启动后空闲时拉取一次；退出时提交并推送
(add-hook 'emacs-startup-hook
          (lambda () (run-with-idle-timer 15 nil #'zk/notes--git "git pull -q --rebase --autostash")))
(add-hook 'kill-emacs-hook
          (lambda () (zk/notes--git (concat zk/notes--commit " ; git push -q") t)))

;;; ---------------------------------------------------------------------------
;;; 发布到博客（tasty-transit，Astro）

(use-package ox-gfm
  :after ox)

(defun zk/blog--keyword (name)
  (cadr (assoc name (org-collect-keywords (list name)))))

(defun zk/blog--set-keyword (name value)
  "在文件头部设置 #+NAME: VALUE（已存在则替换）。"
  (save-excursion
    (goto-char (point-min))
    (if (re-search-forward (format "^#\\+%s:.*$" (regexp-quote name)) nil t)
        (replace-match (format "#+%s: %s" name value) t t)
      (goto-char (point-min))
      (while (looking-at "^#\\+") (forward-line 1))
      (insert (format "#+%s: %s\n" name value)))))

(defun zk/blog--yaml-string (s)
  (format "\"%s\"" (replace-regexp-in-string "\"" "\\\\\"" (or s ""))))

(defun zk/blog--copy-images (body note-dir slug)
  "把正文里引用的本地图片复制到博客的 assets/ 下，并改写路径。"
  (let ((assets (expand-file-name "assets" zk/blog-directory)))
    (replace-regexp-in-string
     "!\\[\\([^]]*\\)\\](\\([^)]+\\))"
     (lambda (m)
       (let ((alt (match-string 1 m)) (path (match-string 2 m)))
         (if (string-match-p "\\`\\(https?:\\|/\\)" path)
             m
           (let* ((src (expand-file-name (url-unhex-string (string-remove-prefix "file:" path)) note-dir))
                  (name (concat slug "-" (file-name-nondirectory src))))
             (if (not (file-exists-p src))
                 m
               (make-directory assets t)
               (copy-file src (expand-file-name name assets) t)
               (format "![%s](assets/%s)" alt name))))))
     body t t)))

(defun zk/blog-publish ()
  "把当前 Org 笔记导出成博客文章（Markdown + frontmatter）。
文章信息存在笔记头部的 #+blog_* 关键字里，下次发布会沿用；不想公开的小节打上 :noexport: 标签。"
  (interactive)
  (unless (derived-mode-p 'org-mode) (user-error "请在 Org 笔记里使用"))
  (unless (and zk/blog-directory (file-directory-p zk/blog-directory))
    (user-error "找不到博客目录 %s（在 local.el 里设置 zk/blog-directory）" zk/blog-directory))
  (require 'ox-gfm)
  (let* ((title (or (zk/blog--keyword "TITLE") (user-error "笔记没有 #+title")))
         (slug (or (zk/blog--keyword "BLOG_SLUG")
                   (let ((s (read-string "文章地址（小写英文、数字、短横线，如 xv6-util-lab）：")))
                     (unless (string-match-p "\\`[a-z0-9]+\\(-[a-z0-9]+\\)*\\'" s)
                       (user-error "地址只能用小写英文、数字和短横线"))
                     s)))
         (desc (or (zk/blog--keyword "DESCRIPTION") (read-string "一句话摘要（列表和搜索里显示）：")))
         (tags (let ((bt (zk/blog--keyword "BLOG_TAGS")))
                 (if bt (split-string bt "[ ,，]+" t)
                   (seq-remove (lambda (k) (member k zk/denote-meta-keywords))
                               (split-string (or (zk/blog--keyword "FILETAGS") "") ":" t)))))
         (author (or (zk/blog--keyword "BLOG_AUTHOR") zk/blog-author))
         (draft (member (zk/blog--keyword "BLOG_DRAFT") '("t" "true" "yes")))
         (first-date (zk/blog--keyword "BLOG_DATE"))
         (today (format-time-string "%Y-%m-%d"))
         (target (expand-file-name (concat slug ".md") zk/blog-directory)))
    (when (and (not (zk/blog--keyword "BLOG_SLUG")) (file-exists-p target))
      (user-error "博客里已经有 %s.md 了，换一个地址" slug))
    (let* ((org-md-toplevel-hlevel 2)   ; 页面已经有 <h1>，正文从 ## 开始
           (body (org-export-as 'gfm nil nil t
                                '(:with-toc nil :section-numbers nil :with-author nil
                                  :with-date nil :with-title nil :with-tags nil)))
           (body (zk/blog--copy-images body (file-name-directory buffer-file-name) slug))
           (front (concat "---\n"
                          "title: " (zk/blog--yaml-string title) "\n"
                          "description: " (zk/blog--yaml-string desc) "\n"
                          "pubDate: " (or first-date today) "\n"
                          (if first-date (format "updatedDate: %s\n" today) "")
                          (if tags (concat "tags:\n" (mapconcat (lambda (tg) (concat "  - " tg)) tags "\n") "\n") "")
                          (if author (format "author: %s\n" author) "")
                          (format "draft: %s\n" (if draft "true" "false"))
                          "---\n\n")))
      (unless (y-or-n-p (format "发布到 %s？" (abbreviate-file-name target)))
        (user-error "已取消"))
      (with-temp-file target
        (set-buffer-file-coding-system 'utf-8-unix)
        (insert front body))
      (zk/blog--set-keyword "blog_slug" slug)
      (zk/blog--set-keyword "description" desc)
      (unless first-date (zk/blog--set-keyword "blog_date" today))
      (save-buffer)
      (message "已发布到 %s（%s）。在 Windows 的博客项目里预览、提交即可"
               (abbreviate-file-name target) (if draft "草稿" "公开")))))

;;; ---------------------------------------------------------------------------
;;; 快捷键

(global-set-key (kbd "C-c n B") #'zk/note-book)
(global-set-key (kbd "C-c n L") #'zk/note-lab)
(global-set-key (kbd "C-c n k") #'zk/note-concept)
(global-set-key (kbd "C-c n t") #'zk/study-clock-in)
(global-set-key (kbd "C-c n T") #'org-clock-out)
(global-set-key (kbd "C-c n w") #'zk/weekly-review)
(global-set-key (kbd "C-c n W") #'zk/weekly-copy-row)
(global-set-key (kbd "C-c n S") #'zk/notes-sync)
(global-set-key (kbd "C-c n P") #'zk/blog-publish)
(global-set-key (kbd "C-c n o") #'org-noter)

(provide 'tool-notes)
;;; tool-notes.el ends here
