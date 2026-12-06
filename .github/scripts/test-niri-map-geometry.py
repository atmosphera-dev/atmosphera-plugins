#!/usr/bin/env python3
"""Run the map's pure geometry contract in Qt inside the assigned test VM."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess

QML = '''import QtQuick
import Quickshell
import "MapGeometry.js" as Geometry
ShellRoot {
  Component.onCompleted: {
    const results=[];
    function check(name, actual, expected) {
      results.push({name: name, actual: actual, expected: expected, passed: JSON.stringify(actual) === JSON.stringify(expected)});
    }
    const view=Qt.rect(0,40,200,100), phantom=Qt.rect(0,0,200,40), origin=Qt.point(0,40);
    const rows=[{id:"0",y:0,height:32},{id:"9007199254740992",y:34,height:32},{id:"9007199254740993",y:68,height:48,trailing:true},{id:"14",y:118,height:32}];
    function target(x,y) {return Geometry.targetAt(Qt.point(x,y),view,phantom,origin,rows,200);}
    check("above phantom is not a target",target(50,-1),null);
    check("phantom width is bounded",target(-1,20),null);
    check("phantom is visible target",target(50,20),{kind:"insert"});
    check("visible ordinary row with ID zero",target(50,50),{kind:"row",id:"0"});
    check("row gap is not painted target",target(50,73),null);
    check("trailing row uses its actual height",Geometry.targetAt(Qt.point(50,147),Qt.rect(0,40,200,120),phantom,origin,rows.slice(0,3),200),{kind:"trailing"});
    check("outside viewport height is not target",target(50,160),null);
    check("outside viewport width is not target",target(201,60),null);
    const win=(id, workspaceId, column, row, w, h)=>({id,workspaceId,layout:{posInScrollingLayout:[column,row],tileSize:[w,h]}});
    const ws=(...ids)=>ids.map(id=>({id}));
    const fit=(workspaces,windows,w,h,dragging=false,source=null,maxRowHeight=1000)=>Geometry.fitLayout(workspaces,windows,800,Qt.size(w,h),maxRowHeight,
      {leftInset:12,infoHeight:28,emptyWidth:100},dragging,source);
    const near=(a,b)=>Math.abs(a-b)<0.00001;
    const right=tile=>tile.x+tile.width;
    const bottom=tile=>tile.y+tile.height;
    const one=fit(ws("1","2"),[win("A","1",0,0,400,800)],300,550);
    check("sparse layout grows to height limit",near(one.height,550) && one.rows[0].height>480 && one.width<300,true);
    check("sparse tile used its full row height",near(one.tiles.get("A").height,one.rows[0].height),true);
    check("info text keeps its reserved height",one.rows[1].height,28);
    for (const [w, maxRowHeight] of [[860,64],[1290,80],[1720,120]]) {
      for (const count of [1,2,5]) {
        const windows=Array.from({length:count},(_,i)=>win(String(i),"1",i,0,800,800));
        const capped=fit(ws("1","2"),windows,w,1008,false,null,maxRowHeight);
        check("sparse ultrawide caps " + count + " columns at " + maxRowHeight,
          near(capped.rows[0].height,maxRowHeight) && capped.width<w && capped.height<1008,true);
      }
    }
    check("occupied last row is never mistaken for the info strip",fit(ws("1"),[win("A","1",0,0,400,800)],300,550).rows[0].trailing,false);
    check("no windows use readable chrome",fit(ws("1"),[],300,550).width,100);
    const mixed=fit(ws("1","2","3"),[win("A","1",0,0,1600,800),win("B","2",0,0,500,800),win("C","2",1,0,500,800)],300,780);
    check("width limiter includes each row's own column gaps",near(right(mixed.tiles.get("A")),300) && near(mixed.width,300),true);
    const denseRows=ws(...Array.from({length:51},(_,i)=>String(i)));
    const denseTiles=Array.from({length:100},(_,i)=>win(String(i),"0",0,i,400,8));
    for(let i=1;i<50;i++) denseTiles.push(win("row-"+i,String(i),0,0,400,800));
    for(let i=1;i<90;i++) denseTiles.push(win("col-"+i,"0",i,0,300,800));
    const dense=fit(denseRows,denseTiles,140,180);
    check("all dense tiles fit at positive sizes without a minimum floor",dense.tiles.size===denseTiles.length &&
      Array.from(dense.tiles.values()).every(tile=>tile.width>0 && tile.height>0 && right(tile)<=140.00001 && bottom(tile)<=180.00001),true);
    check("the last tile in a dense stack fits its own row",near(bottom(dense.tiles.get("99")),dense.rows[0].height),true);
    const dragging=fit(denseRows,denseTiles,110,180,true,"0");
    check("drag reserves the insert strip inside the same height budget",dragging.phantomHeight>0 && dragging.height+dragging.phantomHeight<=180.00001,true);
    check("drag reserves the trailing column gutter inside the same width budget",near(right(dragging.tiles.get("col-89"))+dragging.dragGutter,110),true);
    const realView=Qt.rect(0,dragging.phantomHeight,dragging.width,dragging.height);
    const insert=Qt.rect(0,0,dragging.width,dragging.phantomHeight), realOrigin=Qt.point(0,dragging.phantomHeight);
    check("all rows and both workspace targets stay accessible while dragging",[
      Geometry.targetAt(Qt.point(10,0),realView,insert,realOrigin,dragging.rows,dragging.width),
      Geometry.targetAt(Qt.point(10,dragging.rows[49].y+realOrigin.y),realView,insert,realOrigin,dragging.rows,dragging.width),
      Geometry.targetAt(Qt.point(10,dragging.phantomHeight+dragging.height-1),realView,insert,realOrigin,dragging.rows,dragging.width)],
      [{kind:"insert"},{kind:"row",id:"49"},{kind:"trailing"}]);
    const tile=(id,x,y,w,h)=>({id,rect:Qt.rect(x,y,w,h)});
    const rowDrag={windowId:"0",workspaceId:"0",leftEdge:4,gutter:8,columns:[
      [tile("L",12,0,44,32)], [tile("0",60,0,44,32)],
      [tile("T",108,0,52,15),tile("B",108,17,52,15)]]};
    const wider=Qt.rect(0,40,200,100);
    function rowTarget(x,y,drag=rowDrag,mapWidth=160) {
      const t=Geometry.targetAt(Qt.point(x,y),wider,phantom,origin,rows,mapWidth,drag);
      return t?.seam ? [t.kind,t.workspaceId,t.anchorId,t.index??null,t.seam.x,t.seam.y,t.seam.width,t.seam.height] : t;
    }
    check("vertical seam before first column",rowTarget(8,52),["gap","0",null,null,8,0,0,32]);
    check("both adjacent singleton gaps and its source tile are no-ops",[rowTarget(58,52),rowTarget(80,52),rowTarget(106,52)],[null,null,null]);
    check("vertical seam after final full-width column",rowTarget(164,52),["gap","0","T",null,164,0,0,32]);
    check("stack top/middle/bottom slots use rendered tile edges",[rowTarget(130,42),rowTarget(130,56),rowTarget(130,69)],
      [["stack","0","T",1,108,0,52,0],["stack","0","T",2,108,16,52,0],["stack","0","T",3,108,32,52,0]]);
    const stacked=Object.assign({},rowDrag,{windowId:"T"});
    check("expelling a stacked source leaves its surviving column as the anchor",rowTarget(164,52,stacked),["gap","0","B",null,164,0,0,32]);
    check("reordering in own stack excludes source from index and anchor",rowTarget(130,69,stacked),["stack","0","B",2,108,32,52,0]);
    check("tile above its midpoint is unchanged after removing the source",rowTarget(130,60,stacked),null);
    check("right gutter cannot extend another workspace drop target",rowTarget(164,80),null);
    check("source-row projection leaves phantom, cross-row and trailing intact",[rowTarget(50,20),rowTarget(50,80),rowTarget(50,115)],
      [{kind:"insert"},{kind:"row",id:"9007199254740992"},{kind:"trailing"}]);
    const anyRowDrag=Object.assign({},rowDrag,{columnsByWorkspace:new Map([["9007199254740992",[
      [tile("J",12,34,44,32)], [tile("K",60,34,44,15),tile("M",60,51,44,15)], [tile("N",108,34,52,32)]
    ]]])});
    check("destination row gaps use only destination anchors and edges",
      [rowTarget(8,80,anyRowDrag),rowTarget(58,80,anyRowDrag),rowTarget(164,80,anyRowDrag)],
      [["gap","9007199254740992",null,null,8,34,0,32],["gap","9007199254740992","J",null,58,34,0,32],
       ["gap","9007199254740992","N",null,164,34,0,32]]);
    check("destination blank area uses the same placement and seam as the after-last gap",
      [rowTarget(168,80,anyRowDrag,190),rowTarget(185,80,anyRowDrag,190)],
      [rowTarget(164,80,anyRowDrag,190),rowTarget(164,80,anyRowDrag,190)]);
    check("origin blank area still has no placement",rowTarget(185,52,anyRowDrag,190),null);
    check("destination blank area respects the map and viewport bounds",
      [rowTarget(190,80,anyRowDrag,190),rowTarget(200,80,anyRowDrag,210)],[null,null]);
    check("destination row stack slots include all its tiles",
      [rowTarget(80,76,anyRowDrag),rowTarget(80,90,anyRowDrag),rowTarget(80,102,anyRowDrag)],
      [["stack","9007199254740992","K",1,60,34,44,0],["stack","9007199254740992","K",2,60,50,44,0],
       ["stack","9007199254740992","K",3,60,66,44,0]]);
    check("entering another row does not change origin no-ops or special strips",
      [rowTarget(80,52,anyRowDrag),rowTarget(50,20,anyRowDrag),rowTarget(50,115,anyRowDrag)],
      [null,{kind:"insert"},{kind:"trailing"}]);
    const withGutter=Geometry.fitLayout(ws("1","2","3"),[win("S","1",0,0,250,800),win("D","2",0,0,1600,800)],
      800,Qt.size(300,780),1000,{leftInset:12,infoHeight:28,emptyWidth:100},true,"1",true);
    check("widest destination row reserves its outer gutter inside the fitting budget",
      near(right(withGutter.tiles.get("D"))+withGutter.dragGutter,withGutter.width),true);
    console.log("MAP_GEOMETRY|"+JSON.stringify(results));Qt.callLater(function () { Qt.quit(); });
  }
}
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    if not os.environ.get('TMPDIR'):
        parser.error('set TMPDIR to the guest disk-backed workspace')
    args.output.mkdir()
    source = Path(__file__).resolve().parents[2] / 'niri-windows-map/MapGeometry.js'
    shutil.copy2(source, args.output / source.name)
    (args.output / 'shell.qml').write_text(QML)
    with (args.output / 'shell.log').open('x') as log:
        process = subprocess.run(['timeout', '--kill-after=3', '20', 'qs', '-p', str(args.output), '--no-color'],
                                 stdout=log, stderr=subprocess.STDOUT, timeout=25)
    lines = [line.split('MAP_GEOMETRY|', 1)[1] for line in (args.output / 'shell.log').read_text().splitlines() if 'MAP_GEOMETRY|' in line]
    cases = json.loads(lines[-1]) if lines else []
    passed = process.returncode == 0 and len(cases) == 44 and all(row['passed'] for row in cases)
    (args.output / 'result.json').write_text(json.dumps(dict(passed=passed, exit_code=process.returncode, cases=cases), indent=2) + '\n')
    for row in cases:
        print(row['name'], 'PASS' if row['passed'] else 'FAIL')
    return 0 if passed else 1


if __name__ == '__main__':
    raise SystemExit(main())
