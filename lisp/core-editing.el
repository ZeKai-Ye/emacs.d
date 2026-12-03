;;; core-editing.el --- 编辑辅助 -*- lexical-binding: t -*-
;;; Commentary:
;;   C-=        逐级扩大选区（单词 → 表达式 → 函数…）   C--  缩小
;;   M-j        跳到屏幕上任意字符（输入要跳的字符）
;;   C-x u      可视化撤销树
;;   M-↑/M-↓    上下移动当前行/选区
;;   C-c d      复制当前行/选区
;;; Code:

(use-package expreg
  :bind (("C-=" . expreg-expand)
         ("C--" . expreg-contract)))

(use-package avy
  :bind (("M-j" . avy-goto-char-timer))
  :init (setq avy-timeout-seconds 0.35
              avy-style 'at-full))

(use-package vundo
  :bind ("C-x u" . vundo)
  :config (setq vundo-glyph-alist vundo-unicode-symbols))

(use-package move-dup
  :bind (("M-<up>" . move-dup-move-lines-up)
         ("M-<down>" . move-dup-move-lines-down)
         ("C-c d" . move-dup-duplicate-down)))

(use-package multiple-cursors
  :bind (("C->" . mc/mark-next-like-this)
         ("C-<" . mc/mark-previous-like-this)
         ("C-c m" . mc/mark-all-like-this)))

;; 行尾多余空格：只清理自己改过的行，不动别人的代码
(use-package ws-butler
  :hook ((prog-mode text-mode) . ws-butler-mode))

(provide 'core-editing)
;;; core-editing.el ends here
