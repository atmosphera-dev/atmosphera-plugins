const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const modulePath = path.join(__dirname, '../../noctalia-vantage/ui/TooltipSide.js');
const scope = vm.createContext({});
vm.runInContext(fs.readFileSync(modulePath, 'utf8'), scope, { filename: modulePath });

for (const [edge, side] of [['top', 'bottom'], ['left', 'right'], ['bottom', 'top'],
                           ['right', 'left'], ['none', 'bottom'], [undefined, 'bottom']]) {
    assert.equal(scope.oppositeBarEdge(edge), side, `global edge ${edge}`);
}
console.log('Vantage tooltip side: 6/6');
