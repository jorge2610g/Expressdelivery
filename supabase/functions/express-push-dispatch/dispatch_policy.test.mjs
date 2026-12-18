import test from 'node:test';
import assert from 'node:assert/strict';
import { campaignDelayMs, sharePending } from './dispatch_policy.ts';

test('only overlapping reads share a config, including on rejection', async () => {
  let calls = 0;
  const read = sharePending(async () => {
    if (++calls === 1) throw new Error('offline');
    return calls;
  });
  const results = await Promise.allSettled([read(),read()]);
  assert.ok(results.every(r => r.status === 'rejected'));
  assert.equal(calls, 1);
  const batch = await Promise.all(Array.from({length:561}, () => read()));
  assert.ok(batch.every(value => value === 2));
  assert.equal(await read(), 3);
});

test('only bulk admin announcements are staggered', () => {
  for (const type of ['ride_request','delivery_assigned','emergency','service_message','general']) {
    assert.equal(campaignDelayMs(type,'campaign',false,()=>0.8),0);
  }
  assert.equal(campaignDelayMs('admin_announcement',null,false,()=>0.8),0);
  assert.equal(campaignDelayMs('admin_announcement','id',true,()=>0.8),0);
  assert.equal(campaignDelayMs('admin_announcement','id',false,()=>0.5),400);
  assert.equal(campaignDelayMs('admin_announcement','id',false,()=>0.9999),799);
});
