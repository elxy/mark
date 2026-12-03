import Foundation

/// 页内搜索：在 WebView 里用 JS 把匹配文本包进 <mark class="mh-hit">，返回匹配总数与当前位置。
///
/// - 匹配跨行内元素（如 `**粗体**、` 这种跨节点的情况）也能命中；
/// - 跳过公式（`<math>`）内部，避免把 MathML 拆坏；
/// - 安装脚本幂等，页面重新加载后再次注入即可。
enum FindInPage {
    static let install = #"""
    (function () {
      if (window.__mh) return;
      var MARK = "mh-hit";
      var hits = [];
      var cur = -1;

      function clear() {
        var marks = document.querySelectorAll("mark." + MARK);
        for (var i = 0; i < marks.length; i++) {
          var m = marks[i], p = m.parentNode;
          if (!p) continue;
          while (m.firstChild) p.insertBefore(m.firstChild, m);
          p.removeChild(m);
          p.normalize();
        }
        hits = [];
        cur = -1;
      }

      function collect() {
        var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, {
          acceptNode: function (n) {
            if (!n.nodeValue || !n.nodeValue.trim()) return NodeFilter.FILTER_REJECT;
            var p = n.parentElement;
            if (!p || /^(SCRIPT|STYLE|NOSCRIPT)$/.test(p.tagName)) return NodeFilter.FILTER_REJECT;
            if (p.closest("math, merror")) return NodeFilter.FILTER_REJECT;
            return NodeFilter.FILTER_ACCEPT;
          }
        });
        var out = [];
        while (walker.nextNode()) out.push(walker.currentNode);
        return out;
      }

      function build(q) {
        clear();
        var needle = q.toLowerCase();
        if (!needle) return 0;
        var nodes = collect(), text = "", where = [];
        for (var i = 0; i < nodes.length; i++) {
          var v = nodes[i].nodeValue;
          for (var j = 0; j < v.length; j++) where.push([nodes[i], j]);
          text += v;
        }
        var hay = text.toLowerCase(), found = [];
        var at = hay.indexOf(needle);
        while (at >= 0) {
          found.push([at, at + needle.length]);
          at = hay.indexOf(needle, at + needle.length);
        }
        // 从后往前包，避免先插入的 mark 影响后面的偏移
        for (var k = found.length - 1; k >= 0; k--) {
          var s = found[k][0], e = found[k][1];
          var r = document.createRange();
          r.setStart(where[s][0], where[s][1]);
          r.setEnd(where[e - 1][0], where[e - 1][1] + 1);
          var m = document.createElement("mark");
          m.className = MARK;
          m.appendChild(r.extractContents());
          r.insertNode(m);
        }
        hits = Array.prototype.slice.call(document.querySelectorAll("mark." + MARK));
        return hits.length;
      }

      function show(dir) {
        if (!hits.length) return { total: 0, index: 0 };
        if (cur >= 0 && hits[cur]) hits[cur].classList.remove("mh-current");
        cur = (cur + dir + hits.length) % hits.length;
        var h = hits[cur];
        h.classList.add("mh-current");
        h.scrollIntoView({ block: "center", behavior: "auto" });
        return { total: hits.length, index: cur + 1 };
      }

      window.__mh = {
        search: function (q, backwards) {
          var n = build(q);
          cur = -1;
          return n ? show(backwards ? -1 : 1) : { total: 0, index: 0 };
        },
        next: function (dir) { return show(dir); },
        clear: clear
      };
    })();
    """#

    static func search(_ query: String, backwards: Bool) -> String {
        "\(install)\nwindow.__mh.search(\(literal(query)), \(backwards));"
    }

    static func step(_ direction: Int) -> String {
        "window.__mh ? window.__mh.next(\(direction)) : { total: 0, index: 0 };"
    }

    static let clear = "window.__mh && window.__mh.clear();"

    /// JSON 字符串就是合法的 JS 字符串字面量
    private static func literal(_ string: String) -> String {
        guard let data = try? JSONEncoder().encode(string),
              let text = String(data: data, encoding: .utf8) else { return "\"\"" }
        return text
    }
}
