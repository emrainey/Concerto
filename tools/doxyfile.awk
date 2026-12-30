# Copyright (C) 2026 Erik Rainey
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Rewrite path-related variables in a Doxyfile so that relative paths resolve
# against the module source directory (SDIR), tool paths match the build host,
# and output paths fit Concerto's out-of-tree documentation directory.

function sh_quote(s,    q) {
    q = s
    gsub(/'/, "'\\''", q)
    return "'" q "'"
}

function is_abs_or_var(p) {
    if (substr(p, 1, 1) == "/") return 1
    if (p ~ /^[A-Za-z]:[\/\\]/) return 1
    if (substr(p, 1, 2) == "\\\\") return 1
    if (substr(p, 1, 2) == "$(") return 1
    return 0
}

function norm_path(p,    is_abs, win_drive, n, parts, out, depth, i, seg, res) {
    is_abs = 0
    win_drive = ""
    if (p ~ /^[A-Za-z]:[\/\\]/) {
        win_drive = substr(p, 1, 2)
        p = substr(p, 3)
        gsub(/\\/, "/", p)
        is_abs = 1
    } else if (substr(p, 1, 1) == "/") {
        is_abs = 1
    }
    n = split(p, parts, "/")
    depth = 0
    for (i = 1; i <= n; i++) {
        seg = parts[i]
        if (seg == "" || seg == ".") {
            continue
        } else if (seg == "..") {
            if (depth > 0 && out[depth] != "..") {
                depth--
            } else if (!is_abs) {
                out[++depth] = ".."
            }
        } else {
            out[++depth] = seg
        }
    }
    res = ""
    for (i = 1; i <= depth; i++) {
        res = (i == 1 ? out[i] : res "/" out[i])
    }
    if (win_drive != "") {
        return win_drive "/" res
    } else if (is_abs) {
        return "/" res
    } else if (res == "") {
        return "."
    }
    return res
}

function format_token(val, was_quoted) {
    if (was_quoted || index(val, " ") > 0 || index(val, "\t") > 0) {
        return "\"" val "\""
    }
    return val
}

function rewrite_path_value(val) {
    if (val == "" || is_abs_or_var(val)) {
        return val
    }
    return norm_path(SDIR "/" val)
}

function rewrite_pattern_value(val) {
    # Plain glob patterns (e.g. *.c, *.h) have no directory separator: leave as-is.
    # Only rewrite relative path-qualified patterns (e.g. ../include/*.h).
    if (val == "" || index(val, "/") == 0) {
        return val
    }
    if (substr(val, 1, 1) == "*" || is_abs_or_var(val)) {
        return val
    }
    return norm_path(SDIR "/" val)
}

function tool_exists(tag, p,    target) {
    if (p == "") return 0
    if (IS_WINDOWS == "1") return 1
    if (tag == "PERL_PATH") {
        target = p
    } else if (tag == "DOT_PATH") {
        target = p "/dot"
    } else if (tag == "MSCGEN_PATH") {
        target = p "/mscgen"
    } else if (tag == "DIA_PATH") {
        target = p "/dia"
    } else {
        return 1
    }
    return (system("test -x " sh_quote(target)) == 0)
}

function resolve_tool_value(tag, val,    resolved) {
    if (user_tool[tag] != "") {
        return user_tool[tag]
    }
    resolved = val
    if (resolved != "" && !is_abs_or_var(resolved)) {
        resolved = norm_path(SDIR "/" resolved)
    }
    if (resolved == "" || !tool_exists(tag, resolved)) {
        if (host_tool[tag] != "") {
            return host_tool[tag]
        }
    }
    return resolved
}

function transform_value_list(tag, s,    len, i, c, res, tok, quoted, new_tok, j, ch) {
    len = length(s)
    i = 1
    res = ""
    while (i <= len) {
        c = substr(s, i, 1)
        if (c == " " || c == "\t") {
            res = res c
            i++
        } else if (c == "#") {
            # Inline comment: copy rest of line verbatim
            res = res substr(s, i)
            break
        } else if (c == "\"") {
            quoted = 1
            i++
            tok = ""
            while (i <= len) {
                ch = substr(s, i, 1)
                if (ch == "\\" && i < len && substr(s, i + 1, 1) == "\"") {
                    tok = tok "\\\""
                    i += 2
                } else if (ch == "\"") {
                    i++
                    break
                } else {
                    tok = tok ch
                    i++
                }
            }
            if (tag == "INPUT" && tok != "") seen_input_val = 1
            if (tag in path_tags) {
                new_tok = rewrite_path_value(tok)
            } else if (tag == "FILE_PATTERNS") {
                new_tok = rewrite_pattern_value(tok)
            } else {
                new_tok = tok
            }
            res = res format_token(new_tok, quoted)
        } else {
            quoted = 0
            tok = ""
            while (i <= len) {
                ch = substr(s, i, 1)
                if (ch == " " || ch == "\t" || ch == "#" || ch == "\"") {
                    break
                }
                tok = tok ch
                i++
            }
            if (tag == "INPUT" && tok != "") seen_input_val = 1
            if (tag in path_tags) {
                new_tok = rewrite_path_value(tok)
            } else if (tag == "FILE_PATTERNS") {
                new_tok = rewrite_pattern_value(tok)
            } else {
                new_tok = tok
            }
            res = res format_token(new_tok, quoted)
        }
    }
    return res
}

function transform_tool_line(tag, s,    len, i, c, lead_ws, comment_part, val, quoted, ch, new_val) {
    len = length(s)
    i = 1
    lead_ws = ""
    while (i <= len) {
        c = substr(s, i, 1)
        if (c == " " || c == "\t") {
            lead_ws = lead_ws c
            i++
        } else {
            break
        }
    }
    val = ""
    quoted = 0
    comment_part = ""
    if (i <= len) {
        c = substr(s, i, 1)
        if (c == "#") {
            comment_part = substr(s, i)
        } else if (c == "\"") {
            quoted = 1
            i++
            while (i <= len) {
                ch = substr(s, i, 1)
                if (ch == "\"") {
                    i++
                    break
                }
                val = val ch
                i++
            }
            comment_part = substr(s, i)
        } else {
            while (i <= len) {
                ch = substr(s, i, 1)
                if (ch == "#") {
                    comment_part = substr(s, i)
                    break
                }
                val = val ch
                i++
            }
            sub(/[ \t]+$/, "", val)
        }
    }
    new_val = resolve_tool_value(tag, val)
    if (new_val == "") {
        return lead_ws comment_part
    }
    if (lead_ws == "") lead_ws = " "
    return lead_ws format_token(new_val, quoted) comment_part
}

BEGIN {
    # Source/resource path tags resolved relative to SDIR
    path_tags["LATEX_HEADER"] = 1
    path_tags["LATEX_FOOTER"] = 1
    path_tags["DOTFILE_DIRS"] = 1
    path_tags["MSCFILE_DIRS"] = 1
    path_tags["PROJECT_LOGO"] = 1
    path_tags["CITE_BIB_FILES"] = 1
    path_tags["INPUT"] = 1
    path_tags["IMAGE_PATH"] = 1
    path_tags["EXAMPLE_PATH"] = 1
    path_tags["INCLUDE_PATH"] = 1
    path_tags["DIAFILE_PATH"] = 1
    path_tags["DIAFILE_DIRS"] = 1
    path_tags["HTML_HEADER"] = 1
    path_tags["HTML_FOOTER"] = 1
    path_tags["HTML_STYLESHEET"] = 1
    path_tags["HTML_EXTRA_STYLESHEET"] = 1
    path_tags["HTML_EXTRA_FILES"] = 1
    path_tags["LATEX_EXTRA_STYLESHEET"] = 1
    path_tags["LATEX_EXTRA_FILES"] = 1
    path_tags["LAYOUT_FILE"] = 1
    path_tags["EXCLUDE"] = 1
    path_tags["STRIP_FROM_PATH"] = 1
    path_tags["STRIP_FROM_INC_PATH"] = 1

    # Host tool path tags
    tool_tags["PERL_PATH"] = 1
    tool_tags["DOT_PATH"] = 1
    tool_tags["MSCGEN_PATH"] = 1
    tool_tags["DIA_PATH"] = 1

    user_tool["PERL_PATH"] = USER_PERL_PATH
    user_tool["DOT_PATH"] = USER_DOT_PATH
    user_tool["MSCGEN_PATH"] = USER_MSCGEN_PATH
    user_tool["DIA_PATH"] = USER_DIA_PATH

    host_tool["PERL_PATH"] = HOST_PERL_PATH
    host_tool["DOT_PATH"] = HOST_DOT_PATH
    host_tool["MSCGEN_PATH"] = HOST_MSCGEN_PATH
    host_tool["DIA_PATH"] = HOST_DIA_PATH

    cont_tag = ""
    seen_input_val = 0
}

{
    sub(/\r$/, "")
    line = $0

    # Pure comment lines pass through untouched
    if (line ~ /^[ \t]*#/) {
        print line
        next
    }

    # Blank lines terminate any continuation
    if (line ~ /^[ \t]*$/) {
        cont_tag = ""
        print line
        next
    }

    # Check trailing line continuation backslash
    has_cont = 0
    cont_suffix = ""
    if (line ~ /\\[ \t]*$/) {
        has_cont = 1
        match(line, /\\[ \t]*$/)
        cont_suffix = substr(line, RSTART)
        line = substr(line, 1, RSTART - 1)
    }

    if (cont_tag != "") {
        if ((cont_tag in path_tags) || cont_tag == "FILE_PATTERNS") {
            print transform_value_list(cont_tag, line) cont_suffix
        } else {
            print line cont_suffix
        }
        if (!has_cont) {
            cont_tag = ""
        }
        next
    }

    # Match TAG = VALUE or TAG += VALUE
    if (match(line, /^[ \t]*[A-Za-z0-9_]+[ \t]*\+?=/) > 0) {
        prefix = substr(line, 1, RLENGTH)
        val_part = substr(line, RLENGTH + 1)

        # Extract tag name and operator
        tag = prefix
        sub(/^[ \t]*/, "", tag)
        sub(/[ \t]*\+?=$/, "", tag)

        op = (prefix ~ /\+=$/) ? "+=" : "="

        if (tag == "INPUT" && op == "=") {
            seen_input_val = 0
        }

        if (tag in tool_tags) {
            seen_tool[tag] = 1
            print prefix transform_tool_line(tag, val_part) cont_suffix
        } else if ((tag in path_tags) || tag == "FILE_PATTERNS") {
            print prefix transform_value_list(tag, val_part) cont_suffix
        } else {
            print line cont_suffix
        }

        if (has_cont) {
            cont_tag = tag
        }
        next
    }

    print line cont_suffix
}

END {
    print ""
    print "# Concerto build system overrides"
    if (!seen_input_val && SDIR != "") {
        print "INPUT = " format_token(SDIR, 0)
    }
    if (EXTRA_INCLUDE_PATH != "") {
        print "INCLUDE_PATH += " transform_value_list("INCLUDE_PATH", EXTRA_INCLUDE_PATH)
    }
    if (OUTPUT_DIR != "") {
        print "OUTPUT_DIRECTORY = " format_token(OUTPUT_DIR, 0)
    }
    print "HTML_OUTPUT = html"
    print "LATEX_OUTPUT = latex"
    if (WARN_LOG != "") {
        print "WARN_LOGFILE = " format_token(WARN_LOG, 0)
    }
    if (TAG_FILE != "") {
        print "GENERATE_TAGFILE = " format_token(TAG_FILE, 0)
    }
    if (PROJ_NUM != "") {
        print "PROJECT_NUMBER = " format_token(PROJ_NUM, 0)
    }
    for (t in tool_tags) {
        if (user_tool[t] != "" && !(t in seen_tool)) {
            print t " = " format_token(user_tool[t], 0)
        }
    }
}
