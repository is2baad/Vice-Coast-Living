# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Names that nothing defines, in every module of core/: a slip of the keyboard is nil in Luau, and says nothing.

The Lua 5.1 bytecode of each file is read for the globals it uses; no module is run. Needs the "lupa" package.
"""
import os
import re
import struct
import sys

from lupa.lua51 import LuaRuntime

KNOWN=set("""_G _VERSION assert error getmetatable setmetatable ipairs pairs next pcall xpcall print rawequal rawget rawset rawlen select tonumber tostring
type typeof unpack require string table math coroutine bit32 utf8 os buffer vector debug vise WAIT gcinfo collectgarbage loadstring load setfenv getfenv newproxy task""".split())
def globs(b):
    p=12; out=[]
    def u4():
        nonlocal p; v=struct.unpack_from("<I",b,p)[0]; p+=4; return v
    st=b[8]
    def s():
        nonlocal p; n=int.from_bytes(b[p:p+st],"little"); p+=st; v=b[p:p+n-1] if n else b""; p+=n; return v.decode("latin1")
    def fn():
        nonlocal p
        s(); u4(); u4(); p+=4
        code=[u4() for _ in range(u4())]; k=[]
        for _ in range(u4()):
            t=b[p]; p+=1
            if t==1: k.append(b[p]); p+=1
            elif t==3: k.append(0); p+=8
            elif t==4: k.append(s())
            else: k.append(None)
        n=u4()
        for _ in range(n): fn()
        lines=[u4() for _ in range(u4())]
        for _ in range(u4()): s(); u4(); u4()
        for _ in range(u4()): s()
        for i,c in enumerate(code):
            if c&63 in (5,7): out.append((k[c>>14],lines[i] if lines else 0,"set" if c&63==7 else "get"))
    fn(); return out
L=LuaRuntime(encoding=None); comp=L.eval(b"function(s,n) local f,e=loadstring(s,n) if not f then return nil,e end return string.dump(f) end")
root=sys.argv[1] if len(sys.argv)>1 else os.path.dirname(os.path.dirname(os.path.abspath(__file__))); bad=0; seen=0; not_read=[]
for d,_,fs in os.walk(os.path.join(root,"core")):
    for f in sorted(fs):
        if not f.endswith(".luau"): continue
        r=comp(open(os.path.join(d,f),"rb").read(),b"@"+f.encode())
        if isinstance(r,tuple):         # Lua 5.1 refuses [[ inside [[ ]], Luau does not
            r=comp(re.sub(rb"\[\[(.*?)\]\]",rb"[=[\1]=]",open(os.path.join(d,f),"rb").read(),flags=re.S),b"@"+f.encode())
        if isinstance(r,tuple): not_read.append((f,r[1])); continue
        seen+=1
        for name,line,what in globs(r):
            if name not in KNOWN: bad+=1; print(f"{f}:{line}: {what} {name}")
print("files read",seen,"unknown names",bad); [print("NOT READ",*x) for x in not_read]
sys.exit(1 if bad or not_read else 0)
