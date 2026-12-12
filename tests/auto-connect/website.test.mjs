import test from 'node:test'
import assert from 'node:assert/strict'
import { afterLogin, beforeLogin, collect, readRequest, returnURL } from './website.mjs'

const expires = () => Date.now()+180000
const pair = await crypto.subtle.generateKey({name:'ECDH',namedCurve:'P-256'},true,['deriveBits'])
const req = {v:1,port:35701,apps:['codex','image','claude','antigravity'],expires:expires(),
  public: Buffer.from(await crypto.subtle.exportKey('raw',pair.publicKey)).toString('base64url'),
  id: Buffer.alloc(32,5).toString('base64url')}
const fragment = (overrides={}) => '#'+Buffer.from(JSON.stringify({...req,...overrides})).toString('base64url')
const source = 'http://127.0.0.1:35701/'
const request = overrides => readRequest(fragment(overrides),source)
const credential = (group_id, fields = {}) => ({group_id,name:'分组名',id:group_id,
  key:'synthetic_group_value_'+group_id,created_at:'2026-09-01T00:00:00Z',status:'active',...fields})
function api(keys=[]) {
  const created = []
  const groups = [{id:8,app:'codex',name:'第一组'},{id:4,app:'codex',name:'第二组'},
    {id:11,app:'image',name:'画图'},{id:2,app:'claude',name:'Claude'}]
  return { loggedIn:true, created, balance:0, async availableGroups(){return groups},
    importAppForGroup:g=>g.app,async listAll(id){return keys.filter(k=>k.group_id===id)},
    async createWithIdempotency(body, id){
      created.push({body,id})
      const key=credential(body.group_id,{name:body.name})
      keys.push(key)
      return {key}
    }, isNetworkError:err=>err.message==='offline'}
}
test('直接访问、缺少来源、过期、重复用途、非本机或伪造参数均不能自动创建', async ()=>{
  const stub = api()
  for (const invalid of [{expires:1},{v:2},{port:80},{id:'opaque'},{apps:['image','image']},
    {apps:[['codex']]},{apps:[]},{url:'https://other.invalid'},{automatic:true},{key:'dummy'}]){
    assert.equal(request(invalid),null)
  }
  for (const source of ['', 'http://127.0.0.1:35233/', 'https://not-the-site.invalid/', 'http://127.0.0.1:35701/wrong']) {
    const req=readRequest(fragment(),source)
    assert.equal(req.automatic,false)
    assert.equal(await collect(req,stub),null)
  }
  assert.equal(await collect(readRequest('', ''),stub,true),null)
  assert.equal(await collect(request(),{...stub, loggedIn:false},true),null)
  assert.equal(stub.created.length,0)
  const chosen = await collect(readRequest(fragment({apps:['image']}),''),stub,true)
  assert.equal(chosen.length,1)
  assert.equal(stub.created.length,1)
})
test('登录、注册与邮箱验证只带站内短路径，返回后同一页只能恢复一次',()=>{
  const tab = new Map()
  const storage={getItem:k=>tab.get(k),setItem:(k,v)=>tab.set(k,v),removeItem:k=>tab.delete(k)}
  for (const referrer of [source,'']) {
    assert.equal(beforeLogin(storage,fragment(),referrer),'/auto-connect')
    assert.equal(tab.size,1)
    assert.deepEqual(afterLogin(storage),{req,automatic:referrer===source})
    assert.equal(afterLogin(storage),null)
  }
  beforeLogin(storage,fragment(),source)
  assert.equal(beforeLogin(storage,'#bad',''),null)
  assert.equal(afterLogin(storage),null)
})
test('按可用分组原顺序取首组，跳过无效项，保留限额、余额和原分组，允许部分成功',async()=>{
  const stub=api([
    credential(8,{id:2,key:'older_existing_key_2'}),
    credential(8,{id:5,key:'latest_existing_key_5',status:'quota_exhausted'}),
    credential(8,{id:9,status:'disabled'}),credential(8,{id:10,deleted_at:'2026-10-01'}),
    credential(4,{id:11}),credential(11,{status:'expired'}),credential(11,{status:'inactive'}),
    credential(11,{expires_at:'2000-01-01T00:00:00Z'}),credential(2,{key:'masked****'})])
  const [a,b,c,d]=await collect(request(),stub)
  assert.equal(a.key,'latest_existing_key_5')
  assert.equal(a.notice,'API_KEY_QUOTA_EXHAUSTED')
  assert.equal(b.name,'画图')
  assert.equal(b.notice,'INSUFFICIENT_BALANCE')
  assert.deepEqual(c,{app:'claude',error:'NO_KEY'})
  assert.deepEqual(d,{app:'antigravity',error:'NO_GROUP'})
  assert.deepEqual(stub.created.map(it=>it.body),[{group_id:11,name:'画图'}])
  assert.deepEqual(await collect(request({apps:['opencode']}),stub),[{app:'opencode',error:'UNSUPPORTED'}])
})
test('超时重查且重试使用同一个编号，已创建就不再建',async()=>{
  for(const persisted of [false,true]){
    const keys=[credential(8,{status:'disabled'})]
    const stub=api(keys)
    const ids=[]
    stub.createWithIdempotency=async(body,id)=>{
      ids.push(id)
      if (persisted) keys.push(credential(8))
      if (ids.length===1) throw Error('offline')
      return {key:credential(8)}
    }
    const [result]=await collect(request({apps:['codex']}),stub)
    assert.equal(result.key,credential(8).key)
    assert.equal(ids.length,persisted?1:2)
    assert.equal(new Set(ids).size,1)
    assert.match(ids[0],/^auto-.+-codex-8$/)
  }
})
test('两页并行共用已有分组锁，只建一把，网络异常与明确拒绝各自报告',async()=>{
  const stub=api(), r=request({apps:['image']})
  let lock=Promise.resolve()
  stub.withGroupLock=(group,action)=>(lock=lock.then(action))
  const [a,b]=await Promise.all([collect(r,stub),collect(r,stub)])
  assert.deepEqual(a,b)
  assert.equal(stub.created.length,1)
  const broken=api()
  broken.createWithIdempotency=async()=>{throw Error('denied')}
  assert.equal((await collect(r,broken))[0].error,'CREATE_FAILED')
  broken.availableGroups=async()=>{throw Error('offline')}
  assert.equal((await collect(r,broken))[0].error,'OFFLINE')
})
test('密钥不进地址栏明文，随机回包不能跨批使用',async()=>{
  const item={app:'codex',key:'dummy_credential_with_no_real_value'}
  const a=await returnURL(req,[item]),b=await returnURL(req,[item])
  assert.notEqual(a,b)
  assert.equal(a.split('#')[0],source+'return')
  assert.equal(a.includes(item.key),false)
  await assert.rejects(returnURL({...req,expires:1},[item]),/EXPIRED/)
})
