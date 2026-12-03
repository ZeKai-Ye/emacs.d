;;; tool-greek.el --- 古希腊语阅读（First Greek Book + 自编课程） -*- lexical-binding: t -*-
;;; Commentary:
;; fgb.el 在 site-lisp/ 里。数据目录：
;;   ~/.emacs.d/fgb-data/     First Greek Book 课本数据（版权原因不进 git，从旧电脑拷过来）
;;   ~/.emacs.d/greek-course/ 自编课程（在 git 里）
;; 多调希腊文字体：Gentium Plus，装到 ~/.local/share/fonts/ 后 fc-cache -f。
;;
;;   M-x fgb-course         课程大纲      M-x fgb-course-lesson  打开第 N 课
;;   M-x fgb-start          打开 FGB 原书
;;   课文里：C-c G 是 fgb 的前缀键（d 释义  n/p 上下课  v 本课词汇  l 查 Logeion）
;;; Code:

(require 'cl-lib)

(dolist (cmd '(fgb-mode fgb-start fgb-selftest fgb-course fgb-course-lesson))
  (autoload cmd "fgb" nil t))
(autoload 'fgb-maybe-enable "fgb")

(setq fgb-current-lesson 1
      fgb-display-style 'eldoc)

(defun zk/fgb-maybe-enable ()
  "课文文件显示出来时才开 fgb-mode（加载词表和词形分析比较重）。"
  (when (and buffer-file-name
             (cl-some (lambda (d) (file-in-directory-p buffer-file-name d))
                      (list (expand-file-name "fgb-data" user-emacs-directory)
                            (expand-file-name "greek-course" user-emacs-directory))))
    (zk/call-when-shown #'fgb-maybe-enable)))

(add-hook 'org-mode-hook #'zk/fgb-maybe-enable)

(provide 'tool-greek)
;;; tool-greek.el ends here
