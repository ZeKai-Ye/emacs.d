;;; core-completion.el --- 补全：minibuffer 与代码 -*- lexical-binding: t -*-
;;; Commentary:
;; minibuffer：vertico（竖排候选）+ orderless（空格分隔、乱序匹配）
;;             + marginalia（候选旁的说明）+ consult（增强的搜索/切换命令）
;;             + embark（对候选执行操作）
;; 代码补全：corfu（弹窗）+ cape（额外的补全来源）
;;
;; 常用快捷键：
;;   C-x b     切换缓冲区（含最近文件、书签）
;;   C-s       当前缓冲区搜索（consult-line）
;;   M-s r     项目内全文搜索（ripgrep）   M-s f  找文件
;;   M-g i     跳到函数/标题（imenu）     M-g g  跳到行
;;   M-y       浏览剪贴板历史
;;   C-.       对当前候选/光标处执行操作（embark）   C-;  执行最常用的那个操作
;;; Code:

(use-package vertico
  :hook (after-init . vertico-mode)
  :init
  (setq vertico-count 15
        vertico-cycle t
        vertico-resize nil))

;; 在 minibuffer 里按 DEL 删除整级目录
(use-package vertico-directory
  :ensure nil
  :after vertico
  :bind (:map vertico-map
              ("DEL" . vertico-directory-delete-char)
              ("M-DEL" . vertico-directory-delete-word))
  :hook (rfn-eshadow-update-overlay . vertico-directory-tidy))

(use-package orderless
  :demand t
  :config
  (setq completion-styles '(orderless basic)
        completion-category-defaults nil
        completion-category-overrides '((file (styles basic partial-completion)))))

(use-package marginalia
  :hook (after-init . marginalia-mode))

(use-package consult
  :bind (("C-x b"   . consult-buffer)
         ("C-x 4 b" . consult-buffer-other-window)
         ("C-x r b" . consult-bookmark)
         ("C-s"     . consult-line)
         ("M-y"     . consult-yank-pop)
         ("M-g g"   . consult-goto-line)
         ("M-g i"   . consult-imenu)
         ("M-g I"   . consult-imenu-multi)
         ("M-g o"   . consult-outline)
         ("M-g e"   . consult-compile-error)
         ("M-g f"   . consult-flymake)
         ("M-s r"   . consult-ripgrep)
         ("M-s f"   . consult-fd)
         ("M-s l"   . consult-line-multi)
         ("C-c h"   . consult-history))
  :init
  (setq xref-show-xrefs-function #'consult-xref
        xref-show-definitions-function #'consult-xref
        register-preview-delay 0.3
        register-preview-function #'consult-register-format)
  :config
  ;; 注：Ubuntu / Mint 里 fd 叫 fdfind，consult 会自动识别
  (setq consult-narrow-key "<"
        consult-preview-key '(:debounce 0.3 any)))

(use-package embark
  :bind (("C-." . embark-act)
         ("C-;" . embark-dwim)
         ("C-h B" . embark-bindings))
  :init
  (setq prefix-help-command #'embark-prefix-help-command))

(use-package embark-consult
  :after (embark consult)
  :hook (embark-collect-mode . consult-preview-at-point-mode))

;; 在 grep/ripgrep 结果里直接批量修改：结果缓冲区按 C-c C-p 进入编辑
(use-package wgrep
  :init (setq wgrep-auto-save-buffer t))

;;; 代码补全
(use-package corfu
  :hook (after-init . global-corfu-mode)
  :init
  (setq corfu-auto t
        corfu-auto-delay 0.15
        corfu-auto-prefix 2
        corfu-cycle t
        corfu-preselect 'prompt
        corfu-quit-no-match 'separator
        corfu-popupinfo-delay '(0.4 . 0.2)
        tab-always-indent 'complete
        text-mode-ispell-word-completion nil)
  :config
  (corfu-popupinfo-mode 1)   ; 候选旁显示文档
  (corfu-history-mode 1)
  (add-to-list 'savehist-additional-variables 'corfu-history))

(use-package nerd-icons-corfu
  :after corfu
  :config
  (when (zk/nerd-font-p)
    (add-to-list 'corfu-margin-formatters #'nerd-icons-corfu-formatter)))

(use-package cape
  :init
  (add-hook 'completion-at-point-functions #'cape-file)
  (add-hook 'completion-at-point-functions #'cape-dabbrev))

(provide 'core-completion)
;;; core-completion.el ends here
