;;; core-input.el --- 中文输入：emacs-rime -*- lexical-binding: t -*-
;;; Commentary:
;; rime 输入法直接跑在 Emacs 里，不依赖系统输入法，
;; 在 WSL 和 Mint 上表现完全一致，配置放在 .emacs.d/rime/ 一起进 git。
;;
;;   C-\        切换中/英文输入
;;   写代码时：只在注释和字符串里出中文，代码处自动英文
;;   中文模式下：英文字母后面接着打还是英文；Shift 临时切英文
;;
;; 依赖（Ubuntu / Mint）：sudo apt install librime-dev librime-bin rime-data-luna-pinyin
;; 第一次切换输入法时会自动编译一个小模块（需要 gcc 和 make）。
;; 改了 rime/ 下的设置或换了词库后，M-x rime-deploy 重新部署；
;; 也可以在终端里：rime_deployer --build ~/.emacs.d/rime /usr/share/rime-data ~/.emacs.d/rime/build
;; 想用更好的词库（雾凇拼音 rime-ice），见 README。
;;; Code:

(defun zk/emacs-module-header-dir ()
  "找到 emacs-module.h 所在目录（编译 rime 模块需要）。"
  (seq-find (lambda (d) (and d (file-exists-p (expand-file-name "emacs-module.h" d))))
            (list "/usr/include" "/usr/local/include"
                  (expand-file-name "../include" invocation-directory)
                  (format "/usr/share/emacs/%s/include" emacs-version)
                  (format "/usr/lib/emacs/%s/include" emacs-version))))

(use-package rime
  :if zk/linux-p
  :init
  (when-let* ((dir (zk/emacs-module-header-dir)))
    (setq rime-emacs-module-header-root dir))
  (setq default-input-method "rime"
        rime-user-data-dir (expand-file-name "rime/" user-emacs-directory)
        ;; 候选悬浮在光标下方（和代码补全弹窗一样）
        rime-show-candidate 'posframe
        rime-posframe-style 'horizontal          ; 横排；想竖排改成 'vertical
        rime-posframe-properties '(:internal-border-width 8)
        rime-inline-ascii-trigger 'shift-l
        rime-disable-predicates
        '(rime-predicate-prog-in-code-p          ; 代码里（注释、字符串除外）
          rime-predicate-after-alphabet-char-p   ; 紧跟英文字母
          rime-predicate-org-in-src-block-p      ; org 代码块里
          rime-predicate-org-latex-mode-p        ; org 的 LaTeX 公式里
          rime-predicate-tex-math-or-command-p)) ; LaTeX 数学环境
  :config
  (make-directory rime-user-data-dir t)
  ;; 候选框配色跟随主题：背景用补全弹窗的颜色，当前候选高亮
  (with-eval-after-load 'corfu
    (set-face-attribute 'rime-default-face nil
                        :background (face-background 'corfu-default nil t)
                        :foreground (face-foreground 'default nil t))
    (set-face-attribute 'rime-highlight-candidate-face nil
                        :inherit 'corfu-current :weight 'bold)))

(use-package posframe)

(provide 'core-input)
;;; core-input.el ends here
