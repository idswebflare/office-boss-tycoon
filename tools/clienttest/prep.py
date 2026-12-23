import re, os, glob, sys
src = '/home/claude/obt-repo/src'
names = ['Vector3','Vector2','CFrame','Color3','UDim','UDim2','Enum','Instance','game','workspace','task','typeof','NumberSequence','ColorSequence',
 'NumberRange','TweenInfo','Random','warn','tick','time','UserSettings','NumberSequenceKeypoint','ColorSequenceKeypoint','Rect','PhysicalProperties','DateTime','settings']
prelude = 'local _M = require("./mock")\nlocal ' + ', '.join(names) + ' = ' + ', '.join('_M.'+n for n in names) + '\n'
for f in glob.glob(src + '/**/*.luau', recursive=True):
    name = os.path.basename(f).replace('.server.luau','Server').replace('.client.luau','Client').replace('.luau','')
    s = open(f).read()
    s = s.replace('--!strict', '')
    s = re.sub(r'require\(([A-Za-z_.]*?)\.(\w+)\)', lambda m: 'require("./%s")' % m.group(2), s)
    s = prelude + 'local script = _M.newInstance("ModuleScript", "%s")\n' % name + s
    open(name + '.luau', 'w').write(s)
print('ok')
