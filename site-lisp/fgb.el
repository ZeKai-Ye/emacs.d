;;; fgb.el --- Read White's First Greek Book in Emacs -*- lexical-binding: t; coding: utf-8 -*-

;; Author: Zekai Ye
;; Version: 0.1
;; Package-Requires: ((emacs "28.1"))
;; Keywords: languages, greek

;;; Commentary:

;; 配合 tools/fgb_fetch.py 生成的数据（Org 课文 + vocab.tsv）使用。
;;
;; 功能:
;;   - 光标停在希腊词上 → 回显区 (eldoc) 显示词典形与释义、词尾分析
;;   - 鼠标悬停 → tooltip 显示同样内容
;;   - 可选 posframe 弹窗（装了 posframe 包时，设置 `fgb-display-style'）
;;   - 高亮: 介词前缀 / 增音与重叠 / 时态标记 (σ κ θ) / 词尾
;;     （只给能在词汇表中还原出词典形的词上色，避免乱标）
;;   - 课文导航: 上一课 / 下一课 / 跳到任意课 / 本课词汇表 / Logeion 查词
;;
;; 词形还原是基于词尾表的启发式方法，覆盖第一、二变格和规则动词的常见形式；
;; 第三变格、不规则动词主要靠词汇表里列出的主要形式 (principal parts) 命中。
;;
;; 快捷键 (fgb-mode 开启时):
;;   C-c G d  详细分析光标处的词     C-c G l  在 Logeion 中查
;;   C-c G n  下一课                 C-c G p  上一课
;;   C-c G o  选择课程               C-c G v  本课词汇表
;;   C-c G r  重新加载词汇表

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'seq)
(require 'url-util)
(require 'eldoc)
(require 'org)

(declare-function posframe-show "posframe")
(declare-function posframe-hide "posframe")

;;;; 配置

(defgroup fgb nil
  "First Greek Book reader."
  :group 'applications
  :prefix "fgb-")

(defcustom fgb-directory (expand-file-name "fgb-data" user-emacs-directory)
  "fgb_fetch.py 的输出目录（包含 lessons/ 和 vocab.tsv）。"
  :type 'directory)

(defcustom fgb-course-directory (expand-file-name "greek-course" user-emacs-directory)
  "自编课程目录（syllabus.org、lessons/lesson-NN.org、vocab.tsv）。"
  :type 'directory)

(defcustom fgb-current-lesson nil
  "你目前学到第几课。设置后，后面课次才出现的词会标注“未学”。"
  :type '(choice (const :tag "不限" nil) integer))

(defcustom fgb-display-style 'eldoc
  "光标停留时如何显示释义: `eldoc' 显示在回显区; `posframe' 在光标旁弹窗(需安装 posframe)。"
  :type '(choice (const eldoc) (const posframe)))

(defcustom fgb-idle-delay 0.4
  "posframe 模式下光标停留多久后弹窗（秒）。"
  :type 'number)

(defcustom fgb-highlight t
  "非 nil 时高亮前缀、增音、时态标记和词尾。"
  :type 'boolean)

(defcustom fgb-greek-font nil
  "用于希腊字母（含多调符号）的字体，例如 \"GFS Didot\"、\"Noto Serif\"、\"Gentium Plus\"。
nil 表示不改动字体设置。"
  :type '(choice (const nil) string))

(defface fgb-prefix-face
  '((t :inherit font-lock-keyword-face :underline t))
  "介词前缀。")

(defface fgb-augment-face
  '((t :inherit font-lock-builtin-face :weight bold))
  "增音 / 重叠。")

(defface fgb-tense-face
  '((t :inherit font-lock-constant-face :weight bold))
  "时态标记 σ κ θ 等。")

(defface fgb-ending-face
  '((t :inherit font-lock-type-face :weight bold))
  "词尾。")

;;;; 规则表（写成不带变音符号的形式，加载时会再规范化一次）

(defconst fgb--noun-rules-raw
  '(("ος"  ("ος")                 "主格单数 (第二变格)")
    ("ου"  ("ος" "ον" "ης")       "属格单数")
    ("ω"   ("ος" "ον")            "与格单数 (-ῳ)")
    ("ον"  ("ος" "ον")            "宾格单数 / 中性主宾格单数")
    ("ε"   ("ος")                 "呼格单数")
    ("οι"  ("ος")                 "主格复数")
    ("ων"  ("ος" "ον" "η" "α" "ης" "ας") "属格复数")
    ("οις" ("ος" "ον")            "与格复数")
    ("ους" ("ος")                 "宾格复数")
    ("α"   ("ον" "α" "ος")        "中性主宾格复数 / 阴性主格单数")
    ("η"   ("η" "ης" "ος")        "主格单数 / 与格单数 (-ῃ)")
    ("ης"  ("η" "ης" "α" "ος")    "属格单数 / 阳性主格单数")
    ("ην"  ("η" "ης" "ος")        "宾格单数")
    ("αι"  ("η" "α" "ης" "ας" "ος") "主格复数")
    ("αις" ("η" "α" "ης" "ας" "ος") "与格复数")
    ("ας"  ("α" "η" "ης" "ας" "ος") "宾格复数 / 属格单数")
    ("αν"  ("α" "ας" "ος")        "宾格单数"))
  "名词/形容词词尾: (词尾 可能的词典形词尾 说明)。")

(defconst fgb--verb-rules-raw
  '(;; 主动态
    ("ω"     "现在/将来 主动 1单")
    ("εις"   "现在/将来 主动 2单")
    ("ει"    "现在/将来 主动 3单")
    ("ομεν"  "主动 1复")
    ("ετε"   "主动 2复")
    ("ουσι"  "现在/将来 主动 3复")
    ("ουσιν" "现在/将来 主动 3复")
    ("ον"    "未完成/第二不定过去 1单或3复")
    ("ες"    "未完成/第二不定过去 2单")
    ("εν"    "过去时 3单")
    ("ε"     "过去时 3单")
    ;; 缩合动词常见形式
    ("ωσι"   "缩合动词 3复 (-ῶσι)")
    ("ωσιν"  "缩合动词 3复 (-ῶσιν)")
    ("ωμεν"  "缩合动词 1复 (-ῶμεν)")
    ("ουμεν" "缩合动词 1复 (-οῦμεν)")
    ("ειτε"  "缩合动词 2复 (-εῖτε)")
    ("ουν"   "缩合动词 过去 1单/3复 或不定式")
    ("ουνται" "缩合动词 中被动 3复")
    ("ειται" "缩合动词 中被动 3单")
    ("α"     "不定过去/完成 1单")
    ("ας"    "不定过去/完成 2单")
    ("αμεν"  "不定过去/完成 1复")
    ("ατε"   "不定过去/完成 2复")
    ("αν"    "不定过去 3复")
    ("ασι"   "完成 3复")
    ("ασιν"  "完成 3复")
    ("ειν"   "不定式 (现在/将来/第二不定过去)")
    ("αι"    "不定过去 主动不定式")
    ("εναι"  "完成 主动不定式")
    ;; 中动/被动
    ("ομαι"  "中被动 1单")
    ("η"     "中被动 2单 (-ῃ)")
    ("εται"  "中被动 3单")
    ("ομεθα" "中被动 1复")
    ("εσθε"  "中被动 2复")
    ("ονται" "中被动 3复")
    ("ομην"  "未完成 中被动 1单")
    ("ου"    "中被动 2单 (过去时)")
    ("ετο"   "中被动 3单 (过去时)")
    ("οντο"  "中被动 3复 (过去时)")
    ("αμην"  "不定过去 中动 1单")
    ("ατο"   "不定过去 中动 3单")
    ("αντο"  "不定过去 中动 3复")
    ("ασθαι" "不定过去 中动不定式")
    ("εσθαι" "中被动不定式")
    ("μαι"   "完成 中被动 1单")
    ("σαι"   "完成 中被动 2单")
    ("ται"   "完成 中被动 3单")
    ("μεθα"  "完成 中被动 1复")
    ("σθε"   "完成 中被动 2复")
    ("νται"  "完成 中被动 3复")
    ("σθαι"  "完成 中被动不定式")
    ;; 不定过去被动 (-θην)
    ("ην"    "不定过去被动 1单")
    ("ης"    "不定过去被动 2单")
    ("ημεν"  "不定过去被动 1复")
    ("ητε"   "不定过去被动 2复")
    ("ησαν"  "不定过去被动 3复")
    ("ηναι"  "不定过去被动不定式")
    ;; 分词
    ("ων"    "分词 主格单数阳性")
    ("ουσα"  "分词 主格单数阴性")
    ("οντος" "分词 属格单数")
    ("οντες" "分词 主格复数")
    ("οντα"  "分词 宾格")
    ("ομενος" "中被动分词 主格单数阳性")
    ("ομενη" "中被动分词 主格单数阴性")
    ("ομενον" "中被动分词 中性")
    ("ομενοι" "中被动分词 主格复数")
    ("ομενου" "中被动分词 属格单数")
    ("ομενων" "中被动分词 属格复数")
    ("οντων" "分词 属格复数")
    ("ουσαν" "分词 宾格单数阴性")
    ("μενος" "完成 中被动分词"))
  "动词词尾: (词尾 说明)。")

(defconst fgb--verb-lemma-endings-raw
  '("ω" "εω" "αω" "οω" "ομαι" "εομαι" "αομαι" "οομαι")
  "动词词典形可能的结尾。")

(defconst fgb--tense-signs-raw
  '((""    nil                       (""))
    ("σ"   "时态标记 σ (将来/不定过去)" ("" "τ" "δ" "θ" "ζ"))
    ("ψ"   "σ 与唇音合并 (π β φ + σ)"   ("π" "β" "φ" "πτ"))
    ("ξ"   "σ 与腭音合并 (κ γ χ + σ)"   ("κ" "γ" "χ" "σσ" "ττ"))
    ("κ"   "完成时标记 κ"               ("" "τ" "δ" "θ"))
    ("θ"   "不定过去被动标记 θ"          ("" "τ" "δ"))
    ("θησ" "将来被动标记 θησ"            ("" "τ" "δ")))
  "(时态标记 说明 去掉标记后要试着补回的词干末尾)。")

(defconst fgb--prep-augment-raw
  '(("απε" . "απο") ("αφε" . "απο") ("κατε" . "κατα") ("καθε" . "κατα")
    ("παρε" . "παρα") ("μετε" . "μετα") ("μεθε" . "μετα") ("επε" . "επι")
    ("εφε" . "επι") ("ανε" . "ανα") ("διε" . "δια") ("υπε" . "υπο")
    ("υφε" . "υπο") ("εξε" . "εκ") ("ενε" . "εν") ("συνε" . "συν")
    ("προσε" . "προς") ("περιε" . "περι") ("προε" . "προ") ("εισε" . "εις")
    ("αντε" . "αντι") ("αμφε" . "αμφι") ("υπερε" . "υπερ"))
  "(带增音的前缀形式 . 原介词)。")

(defconst fgb--preps-raw
  '("αμφι" "ανα" "αντι" "απο" "δια" "εις" "εκ" "εξ" "εν" "επι" "κατα"
    "μετα" "παρα" "περι" "προ" "προς" "συν" "συμ" "συλ" "συγ" "υπερ" "υπο"
    ;; 省音形式, 只在后面接元音时才算
    "αμφ" "αντ" "απ" "αφ" "επ" "εφ" "καθ" "κατ" "μεθ" "μετ" "παρ" "υπ" "υφ")
  "可作动词前缀的介词。")

(defconst fgb--elided-preps-raw
  '("αμφ" "αντ" "απ" "αφ" "επ" "εφ" "καθ" "κατ" "μεθ" "μετ" "παρ" "υπ" "υφ"))

;;;; 规范化: 去变音符号、小写、ς→σ

(defvar fgb--norm-cache (make-hash-table :test 'eq))

(defun fgb--base-char (c)
  "C 去掉变音符号后的字母；C 是组合附加符号时返回 nil。"
  (if (eq (get-char-code-property c 'general-category) 'Mn)
      nil
    (let ((d (get-char-code-property c 'decomposition)))
      (if (and (consp d) (integerp (car d)) (not (eq (car d) c)))
          (fgb--base-char (car d))
        c))))

(defun fgb--norm-char (c)
  (let ((v (gethash c fgb--norm-cache 'none)))
    (if (not (eq v 'none))
        v
      (let ((b (fgb--base-char c)))
        (when b
          (setq b (downcase b))
          (when (eq b ?ς) (setq b ?σ)))
        (puthash c b fgb--norm-cache)
        b))))

(defun fgb-normalize (s)
  "把希腊语字符串 S 规范化为无变音符号的小写形式。"
  (concat (delq nil (mapcar #'fgb--norm-char s))))

(defun fgb--normalize-with-pos (beg end)
  "规范化缓冲区 BEG..END 的文本，返回 (字符串 . 每个字符对应的缓冲区位置向量)。"
  (let ((chars nil) (poss nil) (p beg))
    (while (< p end)
      (let ((b (fgb--norm-char (char-after p))))
        (when b (push b chars) (push p poss)))
      (setq p (1+ p)))
    (cons (concat (nreverse chars)) (vconcat (nreverse poss)))))

;; 规则表规范化后的版本（第一次用到时生成）
(defvar fgb--noun-rules nil)
(defvar fgb--verb-rules nil)
(defvar fgb--verb-lemma-endings nil)
(defvar fgb--tense-signs nil)
(defvar fgb--prep-augment nil)
(defvar fgb--preps nil)
(defvar fgb--elided-preps nil)

(defun fgb--prepare-rules ()
  (unless fgb--noun-rules
    (let ((n #'fgb-normalize))
      (setq fgb--noun-rules
            (mapcar (lambda (r) (list (funcall n (nth 0 r)) (mapcar n (nth 1 r)) (nth 2 r)))
                    fgb--noun-rules-raw)
            fgb--verb-rules
            (mapcar (lambda (r) (list (funcall n (nth 0 r)) (nth 1 r))) fgb--verb-rules-raw)
            fgb--verb-lemma-endings (mapcar n fgb--verb-lemma-endings-raw)
            fgb--tense-signs
            (mapcar (lambda (r) (list (funcall n (nth 0 r)) (nth 1 r) (mapcar n (nth 2 r))))
                    fgb--tense-signs-raw)
            fgb--prep-augment
            (mapcar (lambda (p) (cons (funcall n (car p)) (funcall n (cdr p)))) fgb--prep-augment-raw)
            ;; 长的前缀优先匹配
            fgb--preps (sort (mapcar n fgb--preps-raw) (lambda (a b) (> (length a) (length b))))
            fgb--elided-preps (mapcar n fgb--elided-preps-raw)))))

;;;; 词汇表

(cl-defstruct (fgb-entry (:constructor fgb-entry-create))
  head gloss lesson order source)

(defvar fgb--vocab nil "规范化后的词形 → fgb-entry 列表。")
(defvar fgb--entries nil "全部词条（按文件顺序）。")
(defvar fgb--analysis-cache (make-hash-table :test 'equal))
(defvar fgb--full-cache (make-hash-table :test 'equal))

(defun fgb--vocab-files ()
  "要加载的词汇表: ((文件 . 来源) ...)。课程词汇在前，释义优先显示。"
  (list (cons (expand-file-name "vocab.tsv" fgb-course-directory) 'course)
        (cons (expand-file-name "vocab.tsv" fgb-directory) 'fgb)))

(defun fgb--index-entry (table key entry)
  (unless (string-empty-p key)
    (let ((old (gethash key table)))
      (unless (memq entry old)
        (puthash key (append old (list entry)) table)))))

(defun fgb-reload-vocabulary ()
  "（重新）读取课程和 First Greek Book 的词汇表。"
  (interactive)
  (fgb--prepare-rules)
  (clrhash fgb--analysis-cache)
  (clrhash fgb--full-cache)
  (let ((table (make-hash-table :test 'equal))
        (entries nil)
        (i 0)
        (loaded nil))
    (dolist (fs (fgb--vocab-files))
      (let ((file (car fs)) (source (cdr fs)))
        (when (file-readable-p file)
          (push (format "%s" source) loaded)
          (with-temp-buffer
            (let ((coding-system-for-read 'utf-8))
              (insert-file-contents file))
            (dolist (line (split-string (buffer-string) "\n" t))
              (let ((f (split-string line "\t")))
                (when (and (>= (length f) 2) (not (string= (car f) "headword")))
                  (let* ((head (string-trim (nth 0 f)))
                         (e (fgb-entry-create
                             :head head :gloss (string-trim (nth 1 f))
                             :lesson (let ((l (string-to-number (or (nth 2 f) "0"))))
                                       (and (> l 0) l))
                             :order (cl-incf i)
                             :source source))
                         (parts (mapcar #'string-trim (split-string head "[,;]" t)))
                         (lemma (car (split-string (or (car parts) head) "[ (]" t))))
                    (push e entries)
                    ;; 主键: 词典形
                    (when lemma (fgb--index-entry table (fgb-normalize lemma) e))
                    ;; 次键: 主要形式 (λύσω, ἔλυσα…) 及第三变格属格 (ἀνδρός)
                    (dolist (p (cdr parts))
                      (let ((np (fgb-normalize (or (car (split-string p "[ (]" t)) ""))))
                        (when (and (>= (length np) 3)
                                   (not (string-prefix-p "-" p)))
                          (fgb--index-entry table np e))))
                    ;; 第 5 列: 额外列出的词形（不规则/第三变格形式），空格分隔
                    (dolist (form (split-string (or (nth 4 f) "") "[ ,]+" t))
                      (fgb--index-entry table (fgb-normalize form) e))))))))))
    (setq fgb--vocab table
          fgb--entries (nreverse entries))
    (if loaded
        (message "fgb: 已加载 %d 个词条 (%s)" (length fgb--entries)
                 (string-join (nreverse loaded) " + "))
      (message "fgb: 没找到任何 vocab.tsv"))))

(defun fgb--ensure-vocab ()
  (fgb--prepare-rules)
  (unless fgb--vocab (fgb-reload-vocabulary))
  (unless fgb--vocab (setq fgb--vocab (make-hash-table :test 'equal))))

;;;; 词形分析

(defun fgb--redup-p (a c)
  "A ε C 是否像重叠 (λε-λυκα, πε-φευγα, τε-θυκα)。"
  (and (not (memq a '(?α ?ε ?η ?ι ?ο ?υ ?ω)))
       (or (eq a c)
           (member (cons a c) '((?π . ?φ) (?κ . ?χ) (?τ . ?θ))))))

(defun fgb--stem-variants (stem)
  "STEM 去掉增音/重叠后的变体: ((字符串 额外代价 前缀区间 增音区间 增音类型) ...)。
区间是相对于原词开头的下标 (起 . 止)。"
  (let ((vs (list (list stem 0 nil nil nil)))
        (len (length stem)))
    (when (> len 2)
      (pcase (aref stem 0)
        (?ε (push (list (substring stem 1) 1 nil '(0 . 1) 'augment) vs))
        (?η (push (list (concat "ε" (substring stem 1)) 1 nil '(0 . 1) 'augment) vs)
            (push (list (concat "α" (substring stem 1)) 1 nil '(0 . 1) 'augment) vs))
        (?ω (push (list (concat "ο" (substring stem 1)) 1 nil '(0 . 1) 'augment) vs))))
    (when (and (> len 3) (eq (aref stem 1) ?ε)
               (fgb--redup-p (aref stem 0) (aref stem 2)))
      (push (list (substring stem 2) 1 nil '(0 . 2) 'redup) vs))
    (dolist (pa fgb--prep-augment)
      (let ((form (car pa)))
        (when (and (string-prefix-p form stem) (> len (1+ (length form))))
          (push (list (concat (cdr pa) (substring stem (length form))) 1
                      (cons 0 (1- (length form)))
                      (cons (1- (length form)) (length form))
                      'augment)
                vs))))
    (nreverse vs)))

(defun fgb--restore-bases (base restorations)
  (let ((out nil))
    (dolist (r restorations)
      (push (concat base r) out))
    ;; 缩合动词: 时态标记前元音被延长 ποιη-σω ← ποιε-ω, τιμη-σω ← τιμα-ω
    (when (and (> (length base) 1) (not (equal restorations '(""))))
      (let ((last (aref base (1- (length base))))
            (head (substring base 0 -1)))
        (pcase last
          (?η (push (concat head "ε") out) (push (concat head "α") out))
          (?ω (push (concat head "ο") out)))))
    (nreverse out)))

(defun fgb--compute-analyses (w)
  "分析规范化词形 W，返回按可能性排序的分析 plist 列表。"
  (let ((n (length w)) (res nil))
    (cl-flet ((try (key cost &rest props)
                (let ((es (gethash key fgb--vocab)))
                  (when es
                    (push (append (list :key key :entries es :cost cost) props) res)))))
      ;; 0. 词形本身就在词表里 (词典形、不变词、列出的主要形式)
      (try w 0)
      ;; 1. 名词/形容词
      (dolist (r fgb--noun-rules)
        (let ((e (nth 0 r)))
          (when (and (string-suffix-p e w) (>= (- n (length e)) 2))
            (let ((stem (substring w 0 (- n (length e)))) (i 0))
              (dolist (le (nth 1 r))
                (try (concat stem le) (+ 1 (* 0.1 i))
                     :kind 'noun :ending e :ending-desc (nth 2 r)
                     :ending-span (cons (- n (length e)) n))
                (cl-incf i))))))
      ;; 2. 动词
      (dolist (r fgb--verb-rules)
        (let ((e (nth 0 r)))
          (when (and (string-suffix-p e w) (>= (- n (length e)) 2))
            (let ((stem (substring w 0 (- n (length e))))
                  (estart (- n (length e))))
              (dolist (v (fgb--stem-variants stem))
                (let ((vs (nth 0 v)))
                  (dolist (ts fgb--tense-signs)
                    (let ((tt (nth 0 ts)))
                      (when (and (string-suffix-p tt vs)
                                 (>= (- (length vs) (length tt)) 2))
                        (dolist (b (fgb--restore-bases
                                    (substring vs 0 (- (length vs) (length tt)))
                                    (nth 2 ts)))
                          (let ((i 0))
                            (dolist (le fgb--verb-lemma-endings)
                              (try (concat b le)
                                   (+ 1 (nth 1 v) (if (string-empty-p tt) 0 1) (* 0.1 i))
                                   :kind 'verb :ending e :ending-desc (nth 1 r)
                                   :ending-span (cons estart n)
                                   :tense tt :tense-desc (nth 1 ts)
                                   :tense-span (unless (string-empty-p tt)
                                                 (cons (- estart (length tt)) estart))
                                   :prefix-span (nth 2 v)
                                   :aug-span (nth 3 v) :aug-type (nth 4 v))
                              (cl-incf i))))))))))))))
    (setq res (sort res (lambda (a b) (< (plist-get a :cost) (plist-get b :cost)))))
    ;; 不带增音的复合动词也标出介词前缀 (ἀπο-πέμπω)
    (mapcar (lambda (a) (fgb--add-prefix-span w a)) res)))

(defun fgb--add-prefix-span (w a)
  (if (or (not (eq (plist-get a :kind) 'verb))
          (plist-get a :prefix-span)
          (plist-get a :aug-span))
      a
    (let ((key (plist-get a :key)) (found nil))
      (dolist (p fgb--preps)
        (when (and (not found)
                   (string-prefix-p p w)
                   (> (length w) (length p))
                   (string-prefix-p p key)
                   (> (length key) (+ (length p) 2))
                   (or (not (member p fgb--elided-preps))
                       (memq (aref w (length p)) '(?α ?ε ?η ?ι ?ο ?υ ?ω))))
          (setq found p)))
      (if found
          (append (list :prefix-span (cons 0 (length found))) a)
        a))))

(defun fgb-analyze (word)
  "分析希腊词 WORD（可带变音符号），返回分析列表（同一词典形只保留最优的一条）。"
  (fgb--ensure-vocab)
  (let ((w (fgb-normalize word)))
    (when (>= (length w) 1)
      (let ((cached (gethash w fgb--analysis-cache 'none)))
        (if (not (eq cached 'none))
            cached
          (let ((seen nil) (out nil))
            ;; 同一词条（例如经由不同主要形式命中）只保留代价最低的分析
            (dolist (a (fgb--compute-analyses-cached w))
              (let ((es (plist-get a :entries)))
                (unless (cl-every (lambda (e) (memq e seen)) es)
                  (setq seen (append es seen))
                  (push a out))))
            (setq out (nreverse out))
            (puthash w out fgb--analysis-cache)
            out))))))

(defun fgb--span-count (a)
  (cl-count-if (lambda (k) (plist-get a k))
               '(:prefix-span :aug-span :tense-span :ending-span)))

(defun fgb--highlight-analysis (w)
  "规范化词形 W 用于高亮的分析。
先取代价最低的分析确定词条，再在指向同一词条的分析里挑标注最完整的一个
（例如 ἔπεμψαν 整词命中主要形式时，仍能标出 增音 ἐ + 时态 ψ + 词尾 αν）。"
  (let* ((all (fgb--compute-analyses-cached w))
         (best (car all)))
    (when best
      (let* ((es (plist-get best :entries))
             (same (cl-remove-if-not
                    (lambda (a) (cl-some (lambda (e) (memq e es)) (plist-get a :entries)))
                    all))
             (pick best))
        (dolist (a same)
          (when (> (fgb--span-count a) (fgb--span-count pick))
            (setq pick a)))
        pick))))

(defun fgb--compute-analyses-cached (w)
  (let ((c (gethash w fgb--full-cache 'none)))
    (if (not (eq c 'none)) c
      (puthash w (fgb--compute-analyses w) fgb--full-cache))))

(defun fgb--fuzzy (word)
  "找不到时的兜底: 找词干前缀相同的词条（主要针对第三变格）。"
  (let* ((w (fgb-normalize word))
         (stem (if (> (length w) 4) (substring w 0 (- (length w) 2)) w))
         (hits nil))
    (when (>= (length stem) 3)
      (maphash (lambda (k es)
                 (when (and (string-prefix-p (substring stem 0 (max 3 (1- (length stem)))) k)
                            (<= (length k) (+ (length w) 2)))
                   (dolist (e es) (unless (memq e hits) (push e hits)))))
               fgb--vocab))
    (seq-take (sort hits (lambda (a b) (< (fgb-entry-order a) (fgb-entry-order b)))) 3)))

;;;; 显示

(defconst fgb--greek-chars "ΆΈ-Ͽἀ-῝-ͯ"
  "希腊字母（含多调符号区和组合附加符号），用于 skip-chars。")

(defconst fgb--word-re (concat "[" fgb--greek-chars "]+"))

(defun fgb--word-bounds-at-point ()
  (save-excursion
    (let ((p (point)) b)
      (skip-chars-backward fgb--greek-chars)
      (setq b (point))
      (goto-char p)
      (skip-chars-forward fgb--greek-chars)
      (when (< b (point)) (cons b (point))))))

(defun fgb--format-entry (e)
  (let ((l (fgb-entry-lesson e))
        (course (eq (fgb-entry-source e) 'course)))
    (concat (propertize (fgb-entry-head e) 'face 'bold)
            "  " (fgb-entry-gloss e)
            (cond ((null l) "")
                  ((and course fgb-current-lesson (> l fgb-current-lesson))
                   (propertize (format " [第%d课 未学]" l) 'face 'shadow))
                  (course (propertize (format " [第%d课]" l) 'face 'shadow))
                  (t (propertize (format " [FGB %d]" l) 'face 'shadow))))))

(defun fgb--display-entries (es)
  "有课程词条时只显示课程词条（释义更贴合课程），否则显示全部。"
  (or (cl-remove-if-not (lambda (e) (eq (fgb-entry-source e) 'course)) es)
      es))

(defconst fgb--article-forms
  '(("ο" . "m. nom. sg.") ("η" . "f. nom. sg.") ("το" . "n. nom./acc. sg.")
    ("του" . "m./n. gen. sg.") ("τησ" . "f. gen. sg.")
    ("τω" . "m./n. dat. sg.") ("τη" . "f. dat. sg.")
    ("τον" . "m. acc. sg.") ("την" . "f. acc. sg.")
    ("οι" . "m. nom. pl.") ("αι" . "f. nom. pl.") ("τα" . "n. nom./acc. pl.")
    ("των" . "gen. pl.") ("τοισ" . "m./n. dat. pl.") ("ταισ" . "f. dat. pl.")
    ("τουσ" . "m. acc. pl.") ("τασ" . "f. acc. pl."))
  "冠词 ὁ ἡ τό 的各形式（规范化后） → 说明。")

(defun fgb--article-desc (word)
  (when-let* ((d (cdr (assoc (fgb-normalize word) fgb--article-forms))))
    (concat (propertize "ὁ, ἡ, τό" 'face 'bold) "  the (article): " d)))

(defun fgb--analysis-desc (a)
  (let ((parts nil))
    (when (plist-get a :prefix-span)
      (push "前缀" parts))
    (pcase (plist-get a :aug-type)
      ('augment (push "增音" parts))
      ('redup (push "重叠" parts)))
    (when-let ((td (plist-get a :tense-desc)))
      (push td parts))
    (when-let ((e (plist-get a :ending)))
      (push (format "-%s: %s" e (plist-get a :ending-desc)) parts))
    (when parts (string-join (nreverse parts) "，"))))

(defun fgb--doc (word &optional multiline)
  "WORD 的释义字符串。MULTILINE 非 nil 时给出多行（tooltip/弹窗用）。"
  (let ((as (fgb-analyze word))
        (art (fgb--article-desc word))
        (sep (if multiline "\n" "  ｜ ")))
    (cond
     ((and art (or (null as) (<= (length (fgb-normalize word)) 4)))
      ;; 冠词形式短，容易被当成别的词的词尾分析，优先显示冠词
      art)
     (as
      (mapconcat
       (lambda (a)
         (let ((d (fgb--analysis-desc a)))
           (concat (mapconcat #'fgb--format-entry
                              (fgb--display-entries (plist-get a :entries)) "; ")
                   (when d (concat (if multiline "\n   " "  ⟨") d (unless multiline "⟩"))))))
       (seq-take as (if multiline 3 2))
       sep))
     (t
      (when-let ((fz (fgb--fuzzy word)))
        (concat (propertize "? " 'face 'warning)
                (mapconcat #'fgb--format-entry fz sep)))))))

(defun fgb--doc-at-point (&optional multiline)
  (when-let ((bd (fgb--word-bounds-at-point)))
    (let ((word (buffer-substring-no-properties (car bd) (cdr bd))))
      (when-let ((d (fgb--doc word multiline)))
        (concat (propertize word 'face 'font-lock-string-face) " → " d)))))

(defun fgb--eldoc (&rest _)
  (when (eq fgb-display-style 'eldoc)
    (fgb--doc-at-point)))

(defun fgb--help-echo (window _object pos)
  (when (window-live-p window)
    (with-current-buffer (window-buffer window)
      (save-excursion
        (goto-char pos)
        (fgb--doc-at-point t)))))

;;;; posframe 弹窗

(defvar fgb--idle-timer nil)
(defconst fgb--posframe-buffer " *fgb-posframe*")

(defun fgb--posframe-hide ()
  (when (featurep 'posframe) (posframe-hide fgb--posframe-buffer)))

(defun fgb--idle-display ()
  (when (and (bound-and-true-p fgb-mode)
             (eq fgb-display-style 'posframe)
             (require 'posframe nil t))
    (let ((doc (fgb--doc-at-point t)))
      (if doc
          (posframe-show fgb--posframe-buffer
                         :string doc
                         :position (point)
                         :internal-border-width 1
                         :left-fringe 6 :right-fringe 6)
        (fgb--posframe-hide)))))

;;;; 高亮

(defun fgb--ipos (pos end i)
  (if (< i (length pos)) (aref pos i) end))

(defun fgb--fontify-matcher (limit)
  "font-lock 匹配函数: 找下一个能分析的希腊词，用分组 1-4 标出前缀/增音/时态/词尾。"
  (let (done)
    (while (and (not done) (re-search-forward fgb--word-re limit t))
      (let* ((beg (match-beginning 0))
             (end (match-end 0))
             (np (fgb--normalize-with-pos beg end))
             (an (and (> (length (car np)) 0) fgb--vocab
                      (condition-case err
                          (fgb--highlight-analysis (car np))
                        (error
                         (message "fgb: 分析 %s 出错: %S" (car np) err)
                         nil)))))
        (when an
          (let ((pos (cdr np)))
            (cl-flet ((span (k)
                        (let ((s (plist-get an k)))
                          (if (and s fgb-highlight (< (car s) (cdr s)))
                              (list (fgb--ipos pos end (car s)) (fgb--ipos pos end (cdr s)))
                            (list nil nil)))))
              (set-match-data (append (list beg end)
                                      (span :prefix-span) (span :aug-span)
                                      (span :tense-span) (span :ending-span)))
              (setq done t))))))
    done))

(defconst fgb--font-lock-keywords
  '((fgb--fontify-matcher
     (0 '(face nil help-echo fgb--help-echo) prepend t)
     (1 'fgb-prefix-face prepend t)
     (2 'fgb-augment-face prepend t)
     (3 'fgb-tense-face prepend t)
     (4 'fgb-ending-face prepend t))))

;;;; 课文导航

(defun fgb--in-course-p ()
  (and buffer-file-name
       (file-in-directory-p buffer-file-name fgb-course-directory)))

(defun fgb--lesson-file (n &optional course)
  (if course
      (expand-file-name (format "lessons/lesson-%02d.org" n) fgb-course-directory)
    (expand-file-name (format "lessons/fgb-%02d.org" n) fgb-directory)))

(defun fgb--current-lesson-number ()
  (when (and buffer-file-name
             (string-match "\\(?:fgb\\|lesson\\)-\\([0-9]+\\)\\.org\\'" buffer-file-name))
    (string-to-number (match-string 1 buffer-file-name))))

(defun fgb-goto-lesson (n &optional course)
  "打开第 N 课。COURSE 非 nil（或交互调用时身处课程目录）打开自编课程，否则打开 FGB。"
  (interactive (list (read-number "课号: ") (fgb--in-course-p)))
  (let ((f (fgb--lesson-file n course)))
    (if (file-exists-p f)
        (find-file f)
      (user-error "第 %d 课还没有 (%s)" n f))))

(defun fgb-next-lesson ()
  "下一课（在课程里就是课程的下一课，在 FGB 里就是 FGB 的下一课）。"
  (interactive)
  (fgb-goto-lesson (1+ (or (fgb--current-lesson-number) 0)) (fgb--in-course-p)))

(defun fgb-prev-lesson ()
  "上一课。"
  (interactive)
  (fgb-goto-lesson (max 1 (1- (or (fgb--current-lesson-number) 2))) (fgb--in-course-p)))

(defun fgb--lesson-title (file)
  (with-temp-buffer
    (let ((coding-system-for-read 'utf-8))
      (insert-file-contents file nil 0 600))
    (goto-char (point-min))
    (if (re-search-forward "^#\\+TITLE: \\(.*\\)$" nil t)
        (match-string 1)
      (file-name-base file))))

(defun fgb-open-lesson ()
  "从课程列表中选一课打开。"
  (interactive)
  (let* ((ls (lambda (dir re)
               (let ((d (expand-file-name "lessons" dir)))
                 (and (file-directory-p d) (directory-files d t re)))))
         (files (append
                 (funcall ls fgb-course-directory "\\`lesson-[0-9]+\\.org\\'")
                 (funcall ls fgb-directory "\\`fgb-[0-9]+\\.org\\'")))
         (cands (mapcar (lambda (f) (cons (fgb--lesson-title f) f)) files))
         (choice (completing-read "课程: " cands nil t)))
    (find-file (cdr (assoc choice cands)))))

(defun fgb-lesson-vocabulary (n)
  "列出第 N 课的词汇（默认当前课）。"
  (interactive (list (or (fgb--current-lesson-number) (read-number "课号: "))))
  (fgb--ensure-vocab)
  (let* ((src (if (fgb--in-course-p) 'course 'fgb))
         (es (cl-remove-if-not (lambda (e) (and (eql (fgb-entry-lesson e) n)
                                                (eq (fgb-entry-source e) src)))
                               fgb--entries))
         (buf (get-buffer-create (format "*%s 第 %d 课词汇*" (if (eq src 'course) "课程" "FGB") n))))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (org-mode)
        (insert (format "#+TITLE: 第 %d 课词汇 (%d 个)\n\n" n (length es)))
        (dolist (e es)
          (insert (format "| %s | %s |\n"
                          (fgb-entry-head e)
                          (replace-regexp-in-string "|" "/" (fgb-entry-gloss e)))))
        (when es (forward-line -1) (org-table-align))
        (goto-char (point-min))
        (fgb-mode 1)
        (setq buffer-read-only t)))
    (pop-to-buffer buf)))

(defun fgb-describe-word ()
  "在单独窗口中显示光标处单词的全部分析。"
  (interactive)
  (let* ((bd (or (fgb--word-bounds-at-point) (user-error "光标不在希腊词上")))
         (word (buffer-substring-no-properties (car bd) (cdr bd)))
         (as (fgb-analyze word)))
    (with-help-window "*fgb*"
      (princ (format "%s   (规范化: %s)\n\n" word (fgb-normalize word)))
      (if (null as)
          (let ((fz (fgb--fuzzy word)))
            (princ "词汇表里没有还原出词典形。\n")
            (when fz
              (princ "\n可能相关:\n")
              (dolist (e fz) (princ (format "  %s\n" (fgb--format-entry e))))))
        (dolist (a as)
          (dolist (e (plist-get a :entries))
            (princ (format "• %s\n" (fgb--format-entry e))))
          (when-let ((d (fgb--analysis-desc a)))
            (princ (format "    %s\n" d)))
          (princ "\n")))
      (princ "\n(词形分析为启发式结果，仅供参考；C-c G l 用 Logeion 核对)\n"))))

(defun fgb-logeion ()
  "用 Logeion 查光标处的词。"
  (interactive)
  (let* ((bd (or (fgb--word-bounds-at-point) (user-error "光标不在希腊词上")))
         (word (buffer-substring-no-properties (car bd) (cdr bd))))
    (browse-url (concat "https://logeion.uchicago.edu/" (url-hexify-string word)))))

;;;; 自检

(defconst fgb--selftest-words
  '("λόγους" "ἐλύομεν" "ἐλύθη" "λελύκαμεν" "ποιεῖ" "τιμῶσι" "ἔπεμψαν"
    "ἀπέπεμψε" "ἀγαθῆς" "κώμαις" "δώρων" "λύουσα" "καί" "ἀνδρός"))

(defun fgb-selftest ()
  "加载词汇表、分析一组常见词形，结果写到 fgb-data/selftest.txt 并显示。"
  (interactive)
  (let ((out (expand-file-name "selftest.txt" fgb-directory))
        (lines nil))
    (condition-case err
        (progn
          (fgb-reload-vocabulary)
          (push (format "emacs %s, entries %d, keys %d"
                        emacs-version (length fgb--entries)
                        (hash-table-count fgb--vocab))
                lines)
          (dolist (w fgb--selftest-words)
            (let ((a (car (fgb-analyze w)))
                  (h (fgb--highlight-analysis (fgb-normalize w))))
              (push (format "%s\t%s\t%s\tspans=%S"
                            w
                            (if a (mapconcat #'fgb-entry-head (plist-get a :entries) " / ") "-")
                            (or (and a (fgb--analysis-desc a)) "")
                            (and h (list (plist-get h :prefix-span) (plist-get h :aug-span)
                                         (plist-get h :tense-span) (plist-get h :ending-span))))
                    lines)))
          ;; 实际在缓冲区里开一次模式，确认 font-lock/eldoc 不报错
          (with-temp-buffer
            (insert "ἐν τῇ κώμῃ ἦσαν μῑκραὶ σκηναί. τοὺς λόγους ἔπεμψαν.")
            (org-mode)
            (fgb-mode 1)
            (font-lock-ensure)
            (goto-char 20)
            (push (format "doc-at-point: %S" (substring-no-properties (or (fgb--doc-at-point) "nil")))
                  lines)
            (push "font-lock: ok" lines)))
      (error (push (format "ERROR: %S" err) lines)))
    (with-temp-file out
      (insert (string-join (nreverse lines) "\n") "\n"))
    (find-file-other-window out)
    (message "fgb 自检结果已写入 %s" out)))

;;;; 字体

(defcustom fgb-greek-font-candidates
  '("Gentium Plus" "GFS Didot" "Noto Serif" "Palatino Linotype"
    "Times New Roman" "Segoe UI" "DejaVu Serif")
  "`fgb-greek-font' 为 nil 时，按顺序取第一个本机已安装的字体来显示多调希腊文。
Palatino Linotype / Times New Roman / Segoe UI 是 Windows 自带的，都含希腊扩展区。"
  :type '(repeat string))

(defvar fgb--font-applied nil)

(defun fgb--pick-greek-font ()
  (or fgb-greek-font
      (cl-find-if (lambda (f) (find-font (font-spec :family f)))
                  fgb-greek-font-candidates)))

(defun fgb--setup-font (&optional force)
  "让希腊字母（尤其是 U+1F00–1FFF 的多调字符）用支持它们的字体显示。"
  (when (and (display-graphic-p) (or force (not fgb--font-applied)))
    (when-let* ((family (fgb--pick-greek-font)))
      (let ((spec (font-spec :family family)))
        ;; 基本希腊字母、希腊扩展区、组合附加符号都交给同一字体，避免混用导致变音符号错位
        (set-fontset-font t '(#x0370 . #x03ff) spec nil 'prepend)
        (set-fontset-font t '(#x1f00 . #x1fff) spec nil 'prepend)
        (set-fontset-font t '(#x0300 . #x036f) spec nil 'append))
      (setq fgb--font-applied family)
      (message "fgb: 希腊文字体使用 %s" family))))

(defun fgb-set-greek-font (family)
  "手动指定显示希腊文的字体。"
  (interactive
   (list (completing-read "希腊文字体: "
                          (cl-remove-if-not (lambda (f) (find-font (font-spec :family f)))
                                            (delete-dups (copy-sequence (font-family-list)))))))
  (setq fgb-greek-font family)
  (fgb--setup-font t)
  (when (fboundp 'font-lock-flush) (font-lock-flush)))

;;;; 次模式

(defvar fgb-mode-map
  (let ((m (make-sparse-keymap)))
    (define-key m (kbd "C-c G d") #'fgb-describe-word)
    (define-key m (kbd "C-c G l") #'fgb-logeion)
    (define-key m (kbd "C-c G n") #'fgb-next-lesson)
    (define-key m (kbd "C-c G p") #'fgb-prev-lesson)
    (define-key m (kbd "C-c G o") #'fgb-open-lesson)
    (define-key m (kbd "C-c G s") #'fgb-course)
    (define-key m (kbd "C-c G v") #'fgb-lesson-vocabulary)
    (define-key m (kbd "C-c G r") #'fgb-reload-vocabulary)
    m)
  "fgb-mode 的按键。")

;;;###autoload
(define-minor-mode fgb-mode
  "阅读古希腊语时的辅助模式: 悬停释义、词形高亮。"
  :lighter " Ἑλλ"
  :keymap fgb-mode-map
  (if fgb-mode
      (progn
        (fgb--ensure-vocab)
        (fgb--setup-font)
        (font-lock-add-keywords nil fgb--font-lock-keywords 'append)
        (setq-local font-lock-extra-managed-props
                    (cl-adjoin 'help-echo font-lock-extra-managed-props))
        (add-hook 'eldoc-documentation-functions #'fgb--eldoc nil t)
        (eldoc-mode 1)
        (add-hook 'pre-command-hook #'fgb--posframe-hide nil t)
        (unless fgb--idle-timer
          (setq fgb--idle-timer
                (run-with-idle-timer fgb-idle-delay t #'fgb--idle-display))))
    (font-lock-remove-keywords nil fgb--font-lock-keywords)
    (remove-hook 'eldoc-documentation-functions #'fgb--eldoc t)
    (remove-hook 'pre-command-hook #'fgb--posframe-hide t)
    (fgb--posframe-hide))
  (font-lock-flush))

;;;###autoload
(defun fgb-maybe-enable ()
  "在 `fgb-directory' 里的文件中自动开启 `fgb-mode'。加到 `org-mode-hook'。"
  (when (and buffer-file-name
             (or (file-in-directory-p buffer-file-name fgb-directory)
                 (file-in-directory-p buffer-file-name fgb-course-directory)))
    ;; 出错时只在 *Messages* 里记一行，不打断 Emacs 启动 / 桌面恢复
    (condition-case err
        (fgb-mode 1)
      (error (message "fgb: 启用 fgb-mode 失败: %S" err)))))

;;;###autoload
(defun fgb-course ()
  "打开自编课程的大纲。"
  (interactive)
  (find-file (expand-file-name "syllabus.org" fgb-course-directory)))

;;;###autoload
(defun fgb-course-lesson (n)
  "打开自编课程第 N 课（默认 `fgb-current-lesson'）。"
  (interactive (list (read-number "课程第几课: " (or fgb-current-lesson 1))))
  (fgb-goto-lesson n t))

;;;###autoload
(defun fgb-start ()
  "打开 First Greek Book（上次的进度或第 1 课）。"
  (interactive)
  (fgb-goto-lesson (or fgb-current-lesson 1)))

(provide 'fgb)
;;; fgb.el ends here
