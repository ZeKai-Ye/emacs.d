;;; core-project.el --- 项目、git、终端 -*- lexical-binding: t -*-
;;; Commentary:
;; 项目管理用内置的 project.el（不再用 projectile），前缀 C-x p：
;;   C-x p p  切换项目      C-x p f  项目内找文件     C-x p g  项目内搜索
;;   C-x p c  编译          C-x p t  项目里开终端
;; git：C-x g 打开 magit 状态页；行号旁的颜色条表示改动（diff-hl）
;; 终端：C-c t 打开 vterm（真正的终端，能跑 htop、gdb 等全屏程序）
;;; Code:

(use-package project
  :ensure nil
  :init
  (setq project-switch-commands
        '((project-find-file "找文件" ?f)
          (consult-ripgrep "搜索" ?g)
          (project-dired "目录" ?d)
          (magit-project-status "Git" ?m)
          (zk/project-vterm "终端" ?t)))
  :bind (:map project-prefix-map
              ("t" . zk/project-vterm)
              ("m" . magit-project-status))
  :config
  ;; 第一次使用时，在 zk/code-directories 下找出所有 git 项目
  (defun zk/project-index ()
    "把 `zk/code-directories' 下的 git 仓库都加入项目列表。"
    (interactive)
    (dolist (dir zk/code-directories)
      (when (file-directory-p dir)
        (project-remember-projects-under dir t)))))

;;; git
(use-package magit
  :bind (("C-x g" . magit-status)
         ("C-c g b" . magit-blame-addition)
         ("C-c g l" . magit-log-buffer-file))
  :init
  (setq magit-display-buffer-function #'magit-display-buffer-same-window-except-diff-v1
        magit-diff-refine-hunk t
        magit-save-repository-buffers 'dontask))

(use-package diff-hl
  :hook ((prog-mode . diff-hl-mode)
         (dired-mode . diff-hl-dired-mode)
         (magit-post-refresh . diff-hl-magit-post-refresh))
  :config
  (diff-hl-flydiff-mode 1))

;;; 终端：vterm（第一次打开会自动编译模块，需要 cmake 和 libtool-bin）
(use-package vterm
  :if zk/linux-p
  :bind ("C-c t" . vterm)
  :init
  (setq vterm-max-scrollback 10000
        vterm-always-compile-module t
        vterm-kill-buffer-on-exit t))

(defun zk/project-vterm ()
  "在当前项目根目录打开（或切换到）vterm。"
  (interactive)
  (let* ((root (if-let* ((pr (project-current))) (project-root pr) default-directory))
         (default-directory root)
         (name (format "*vterm %s*" (file-name-nondirectory (directory-file-name root)))))
    (if (get-buffer name)
        (pop-to-buffer name)
      (vterm name))))

;;; dired
(use-package dired
  :ensure nil
  :init
  (setq dired-listing-switches "-alh --group-directories-first"
        dired-dwim-target t                 ; 两个 dired 窗口之间复制/移动
        dired-kill-when-opening-new-dired-buffer t
        dired-recursive-copies 'always
        dired-recursive-deletes 'top
        delete-by-moving-to-trash t))

(use-package diredfl
  :hook (dired-mode . diredfl-mode))

;;; 环境变量：从图形界面（WSLg 开始菜单、Mint 桌面）启动时，
;;; PATH 可能缺 ~/.local/bin 等目录，从登录 shell 补上
(use-package exec-path-from-shell
  :if (and zk/linux-p (display-graphic-p))
  :hook (emacs-startup . exec-path-from-shell-initialize) ; 窗口出来后再做，不拖慢启动
  :init
  (setq exec-path-from-shell-arguments '("-l")
        exec-path-from-shell-variables '("PATH" "MANPATH" "LANG" "SSH_AUTH_SOCK")))

(provide 'core-project)
;;; core-project.el ends here
