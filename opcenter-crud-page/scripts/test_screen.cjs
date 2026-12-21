// Exercise the target application's widgets, UI Router and runtime services with isolated HTTP endpoints.
const {chromium} = require('playwright');
const fs = require('node:fs'), path = require('node:path'), assert = require('node:assert/strict');
// Usage: node test_screen.cjs <generated UI> [target UI with common/] [functionalBlock] [moduleName] [appName]
const root = path.resolve(process.argv[2]);
const sample = path.resolve(process.argv[3] || root);
if (process.env.PREVIEW_DIR) process.env.PREVIEW_DIR=path.resolve(process.env.PREVIEW_DIR);
if (process.env.CHROME_BIN) process.env.CHROME_BIN=path.resolve(process.env.CHROME_BIN);
// Some Windows Chromium builds also write debug.log in the working directory.
process.chdir(require('node:os').tmpdir());
const example = require('../assets/TestEquipment.json');
const fb = process.argv[4] || example.functionalBlock;
const moduleName = process.argv[5] || example.module;
const appName = process.argv[6] || (process.argv[4] ? fb.split('.').pop() : example.appName);
if (![fb, moduleName, appName].every(s => /^[A-Za-z_][\w.]*$/.test(s))) throw new Error('Invalid module');
const folder = fb+'/modules/'+moduleName+'/';
const state = JSON.parse(fs.readFileSync(path.join(root,fb+'/modules/'+fb+'.'+moduleName+'.json'))).states[0].id;
const base = '/sit-svc/Application/'+appName+'/odata/';
const config = "angular.module('siemens.simaticit.common').constant('CONFIG',"+JSON.stringify({
    type:'rt',title:'设备台账',theme:'Light',logLevel:'Error',languages:['zh-CN','en-US'],menu:[],home:state,
    applicationServiceUrls:{[appName]:base.slice(0,-1)},dependencies:[]
})+");";
const html = `<!doctype html><html><head dev><meta charset="utf-8">
<link rel="stylesheet" href="common/styles/common-light.min.css"></head>
<body><div data-sit-notification-tile data-sit-tile-title="'Info'" data-sit-tile-content="''" data-sit-tile-type="'info'" data-sit-tile-counter="tileCounter" data-sit-tile-click="" data-sit-tile-popup="true" data-sit-tile-global="true" data-sit-tile-position="'topRight'" id="appLevelNotificationTile"></div><div class="canvas-container" style="height:100vh" ng-include="'common/layout/shell/shell.tpl.html'"></div>
<script src="common/common.vendor.min.js"></script>
<script src="common/scripts/popper.js"></script><script src="common/scripts/bootstrap.js"></script>
<script src="common/common.min.js"></script>
${['module.js',moduleName+'Screen-srv.js',...['list','add','edit','select'].map(m=>moduleName+'Screen-'+m+'-ctrl.js')].map(x=>'<script src="'+folder+x+'"></script>').join('')}
<script>
angular.module('siemens.simaticit.app',['ngCompileExtPreAssignBindings','ngAnimate','ui.router','ngSanitize','ngResource','gridster','ui.bootstrap','siemens.simaticit.common','${fb}.${moduleName}'])

.config(['$compileProvider',function(p){p.preAssignBindingsEnabled(true);}])
.config(['$translateProvider',function(p){p.translations('zh-CN',${fs.readFileSync(path.join(sample,'common/resources/common.zh-CN.json'),'utf8').replace(/^\uFEFF/,'')});p.translations('zh-CN',${fs.readFileSync(path.join(root,fb+'/resources/'+fb+'.'+moduleName+'.zh-CN.json'),'utf8').replace(/^\uFEFF/,'')});p.preferredLanguage('zh-CN');}])
.run(['$state','$rootScope','$timeout',function(s,r,t){
// Isolate shell-only navigation hooks from page routing in this offline host.
r.$$listeners.$stateChangeStart=[];
s.get('home').resolve.checkStartupTasks=function(){return true;};
r.$on('$stateChangeStart',function(e,to){s.toState=to;});
window.s=s; r.$state=s;
r.$on('$stateChangeError',function(e,a,b,c,d,err){console.error('STATE',String(err));});
r.$on('$stateChangeSuccess',function(e,to){r.showPanel=!!(to.data&&to.data.action);});
t(function(){s.go('${state}');},100);
}]);
</script></body></html>`;
async function run(){
 const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME_BIN||undefined,
    env:{...process.env,CHROME_LOG_FILE:path.join(require('node:os').tmpdir(),'op-screen-'+process.pid+'.log')}});
 const page=await browser.newPage({viewport:{width:1366,height:780},locale:'zh-CN',timezoneId:'Asia/Taipei'});
 page.setDefaultTimeout(5000);
 const errors=[],reads=[],posts=[];
 let miss=false,uncertain=false;
 const ver=()=>new Date(Date.UTC(2026,11,14,0,0,posts.length)).toISOString();
 const shot=async name=>process.env.PREVIEW_DIR && page.screenshot({path:path.join(process.env.PREVIEW_DIR,'screen-'+name+'.png')});
 page.on('pageerror',e=>{errors.push(e.message);console.log('ERROR',e.stack.slice(0,640));});
 page.on('console',m=>{if(m.type()==='error')errors.push(m.text().slice(0,390));});
 let rows=Array.from({length:32},(_,i)=>({
   Id:'00000000-0000-4000-a000-'+String(i+1).padStart(12,'0'),Code:'EQ-'+String(i+1).padStart(3,'0'),
   Name:['立式加工中心','数控车床','三坐标测量机','激光打标机'][i%4]+' '+(i+1)+' 号',
   Category:['加工','车削','检测','打标'][i%4],Model:['V-850','CK-6150','CMM-700','LM-20'][i%4],
   Manufacturer:'示例制造厂',Location:'一车间 · '+(i%4+1)+' 线',PurchasePrice:15320.125,
   PurchaseDate:'2025-04-01T08:00:00+08:00',MaintenanceInterval:30,LastMaintenanceTime:'2026-11-01T08:00:01.1234567+08:00',
   Status:String(i%5===1?1:i%5===4?2:0),IsEnabled:i%5!==4,Remark:'联调样例',LastUpdatedOn:'2026-12-13T08:00:00.1234567+08:00'
 }));
 try{
 await page.route('**/*',async route=>{
    const req=route.request(),url=new URL(req.url()),name=decodeURI(url.pathname.slice(1));
    // Some runtimes register unload during bootstrap. Scope this compatibility header to the isolated test page.
    if(!name)return route.fulfill({contentType:'text/html',headers:{'Permissions-Policy':'unload=(self)'},body:html});
    if(name==='config.js')return route.fulfill({contentType:'text/javascript',body:config});
    if(url.pathname.startsWith(base)){
        if(!['GET','POST'].includes(req.method()))errors.push(req.method());
        if(req.method()==='POST'){
            const name=url.pathname.slice(base.length),p=req.postDataJSON().command;
            posts.push({name,p});
            const good=id=>route.fulfill({json:{Succeeded:true,Error:{ErrorCode:0,ErrorMessage:''},Id:id}});
            const bad=message=>route.fulfill({json:{Succeeded:false,Error:{ErrorCode:-9,ErrorMessage:message}}});
            if(uncertain){uncertain=false;return good(null);}
            if(name==='CreateTestEquipment'){
                if(rows.some(r=>r.Code===p.Code))return bad('编码重复');
                const Id='11111111-0000-4000-a000-000000000099';
                rows.unshift({...p,Id,LastUpdatedOn:ver()});return good(Id);
            }
            const row=rows.find(r=>r.Id===p.Id);
            if(!row||p.ExpectedVersion!=='t:'+row.LastUpdatedOn)return bad('版本冲突');
            if(name==='UpdateTestEquipment')Object.assign(row,p);
            else if(name==='DeleteTestEquipment')row.IsEnabled=false;
            else return bad('未知命令');
            row.LastUpdatedOn=ver();return good(row.Id);
        }
        reads.push(url.pathname+url.search);
        const q=url.searchParams, filter=q.get('$filter')||'',skip=Number(q.get('$skip')||0),top=Number(q.get('$top')||100);
        const found=miss?[]:rows.filter(row=>!filter||filter.includes(row.Id)||filter.includes(row.Code));
        miss=false;
        return route.fulfill({json:{'@odata.context':base+'$metadata#TestEquipment','@odata.count':found.length,value:found.slice(skip,skip+top)}});
    }
    const file=path.resolve(name.startsWith('common/')?sample:root,name);
    if((file.startsWith(sample+path.sep)||file.startsWith(root+path.sep))&&fs.existsSync(file)&&fs.statSync(file).isFile())
        return route.fulfill({path:file});
    if(!['config.json','sit-svc/config'].includes(name))errors.push(name);
    return route.fulfill({json:{}});
 });
 await page.goto('http://equipment.test/#/home');
 await page.getByText('EQ-001',{exact:true}).first().waitFor();
 await page.getByText('2',{exact:true}).first().click();
 await page.getByText('EQ-026',{exact:true}).first().waitFor();
 const pageQuery=new URL(reads.at(-1),'http://equipment.test').searchParams;
 assert.match(pageQuery.get('$orderby')||'',/^Code(?: asc)?(?:,|$)/i, 'Expected code sort on page 2: '+reads.at(-1));
 assert.match(reads.at(-1),/\$skip=25/);
 await page.getByText('1',{exact:true}).first().click();
 await page.getByText('EQ-001',{exact:true}).first().click();
 await page.waitForTimeout(300);
 await shot('list');
 await page.locator('.fa-edit:visible').first().click();
 await page.waitForTimeout(1000);
 await shot('edit');
 const side=page.locator('[ui-view="property-area-container"] > .side-panel-property-area-body');
 const fields=side.locator('input');
 const reason=side.locator('textarea').last();
 const action=label=>page.locator('.command-bar-side-panel').getByRole('button',{name:label,exact:true}).click();
 assert.equal(await page.evaluate(()=>window.s.current.name),state+'.edit');
 assert.equal(await page.locator('.command-bar-side-panel').getByRole('button',{name:'保存'}).count(),0);
 await fields.nth(1).fill('已修改');
 await reason.fill('复核资料');
 await reason.blur();
 await action('保存');
 const closed=()=>side.waitFor({state:'detached'});
 const clickIcon=icon=>page.locator('.fa-'+icon+':visible').first().click();
 const pick=async code=>{if(!(await page.locator('.fa-edit:visible').count()))await page.getByText(code,{exact:true}).first().click();};
 await closed();
 assert.equal(posts[0].p.LastMaintenanceTime,'2026-11-01T08:00:01.1234567+08:00');
 assert.equal(posts[0].p.PurchasePrice,15320.125);
 await pick('EQ-001');
 await clickIcon('list-alt');
 await side.locator('sit-property-grid[sit-mode="view"]').waitFor();
 await page.waitForTimeout(250);
 assert.equal(await page.evaluate(()=>window.s.current.name),state+'.select');
 assert.equal(await side.locator('input:enabled,textarea:enabled').count(),0);
 assert.equal(await side.locator('sit-property').count(),13);
 await shot('details');
 await action('关闭');
 await closed();
 await pick('EQ-001');
 await clickIcon('ban');
 await reason.fill('到期停用');
 await reason.blur();
 miss=true;
 await action('停用');
 await side.getByText(/已提交/).waitFor();
 await action('重新查询');
 await closed();
 assert.equal(rows[0].IsEnabled,false);
 assert.equal(rows[0].Status,'0');
 await clickIcon('plus');
 await fields.nth(0).fill('EQ-100');
 assert.equal(await page.evaluate(()=>window.s.current.name),state+'.add');
 await fields.nth(1).fill('新设备');
 await fields.nth(2).fill('加工');
 await reason.fill('录入');
 await reason.blur();
 await side.locator('sit-advanced-select').first().click();
 await page.waitForTimeout(250);
 await side.getByText('正常',{exact:true}).click();
 await action('保存');
 await closed();
 assert.deepEqual(posts.map(x=>x.name),['UpdateTestEquipment','DeleteTestEquipment','CreateTestEquipment']);
 assert.equal(posts[2].p.IsEnabled,true);
 assert.equal(posts[2].p.Status,'0');
 assert.deepEqual(Object.keys(posts[1].p).sort(),['ExpectedVersion','Id','Reason']);
 assert.equal(Object.keys(posts[0].p).length,16);
 assert.equal(posts[0].p.Name,'已修改');
 assert.equal(posts[0].p.ExpectedVersion,'t:2026-12-13T08:00:00.1234567+08:00');
 await page.locator('input[placeholder="搜索设备编码"]:visible').fill('EQ-100');
 await page.locator('input[placeholder="搜索设备编码"]:visible').press('Enter');
 await page.waitForTimeout(600);
 assert.match(decodeURIComponent(reads.at(-1)),/contains\(Code,'EQ-100'\)/);
 await pick('EQ-100');
 await clickIcon('edit');
 await reason.fill('并发校验');
 await reason.blur();
 rows[0].LastUpdatedOn='2026-12-14T09:00:00Z';
 await action('保存');
 await side.getByText(/版本冲突/).waitFor();
 await action('取消');
 await closed();
 await pick('EQ-100');
 await clickIcon('edit');
 await reason.fill('核对结果');
 await reason.blur();
 uncertain=true;
 await action('保存');
 await side.getByText(/提交结果未确认/).waitFor();
 await action('重新查询');
 await side.locator('sit-property-grid[sit-mode="view"]').waitFor();
 assert.equal(posts.length,5);
 await action('关闭');
 await closed();
 const timestamp=rows[0].LastUpdatedOn;
 delete rows[0].LastUpdatedOn;
 await pick('EQ-100');
 await clickIcon('edit');
 await side.getByText(/缺少版本/).waitFor();
 assert.equal(await page.locator('.command-bar-side-panel').getByRole('button',{name:'保存'}).count(),0);
 await action('取消');
 await closed();
 rows[0].LastUpdatedOn=timestamp;
 await page.evaluate(async fbName=>{
    const api=angular.element(document).injector().get(fbName+'.service');
    if (Object.keys(api).sort().join(',') !== 'create,delete,getAll,update') throw new Error('Unexpected dataService API');
 },fb+'.'+moduleName+'.'+moduleName+'Screen');
 await clickIcon('plus');
 await fields.nth(0).fill("A'B &+#中文");
 await fields.nth(1).fill('回读测试');
 await fields.nth(2).fill('检测');
 await reason.fill('新增结果未确认');
 await reason.blur();
 await side.locator('sit-advanced-select').first().click();
 await side.getByText('正常',{exact:true}).click();
 uncertain=true;
 await action('保存');
 await side.getByText(/提交结果未确认/).waitFor();
 const readAttempt=page.waitForRequest(r=>r.method()==='GET' && r.url().includes('$filter='));
 await action('重新查询');
 await readAttempt;
 await side.getByText(/提交结果未确认/).waitFor();
 assert.equal(posts.length,6);
 assert.equal(posts[5].name,'CreateTestEquipment');
 const special=new URL(reads.at(-1),'http://equipment.test').searchParams;

 assert.equal(special.get('$filter'),"Code eq 'A''B &+#中文'");
 assert(reads.every(r=>r.startsWith(base+'TestEquipment?')));
 assert(posts.every(r=>['UpdateTestEquipment','DeleteTestEquipment','CreateTestEquipment'].includes(r.name)));
 assert.equal(reads.filter(r=>r.includes('$count=true')).length>1,true);
 assert.deepEqual(errors,[]);
 console.log('PASS missing version and uncertain write, SIT list and side panels, paging, filter, CRUD, soft disable, retry, stale update, timestamp precision and OData escaping');
 }catch(e){console.log('panel',errors.slice(0,3),posts.length,await page.locator('[ui-view="property-area-container"] > .side-panel-property-area-body').allInnerTexts(),await page.evaluate(()=>window.s.current.name));throw e;}finally{await browser.close();}
}
run().catch(e=>{console.error(e);process.exitCode=1;});
