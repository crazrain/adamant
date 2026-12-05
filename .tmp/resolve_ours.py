import sys, re
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
# keep the "ours" side of every conflict block
s = re.sub(r"<<<<<<< [^\n]*\n(.*?)=======\n.*?>>>>>>> [^\n]*\n", r"\1", s, flags=re.S)
open(p, "w", encoding="utf-8").write(s)
print("resolved", p, "markers_left=", s.count("<<<<<<<"))
