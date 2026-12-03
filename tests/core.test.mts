import assert from 'node:assert/strict';
import { test } from 'node:test';
import { DatabaseSync } from 'node:sqlite';
import { meetingKey, messagePrompt, messageTemplate, nextMeeting } from '../src/meeting.ts';
import { directTask, reviewProposals } from '../src/proposals.ts';
import { initialize, insertTask } from '../src/storage.ts';

const start = '2027-01-19T13:00:00+01:00';
const end = '2027-01-19T14:00:00+01:00';
const evidence = 'Planning meeting from ' + start + ' to ' + end;
const event = { kind: 'calendar', title: 'Planning meeting', evidence, start, end };

test('only accepts a timed calendar proposal grounded in the cited source', () => {
  assert.deepEqual(reviewProposals([event], evidence), [event]);
  assert.deepEqual(reviewProposals([event], 'Different source'), []);
  assert.equal(reviewProposals([{ ...event, start: '2027-01-19T12:00:00Z' }], evidence)[0].kind, 'task');
});

test('invalid, ambiguous or reversed timestamps cannot reach event confirmation', () => {
  for (const bad of [start.slice(0, -6), start.replace('01-19', '02-30'), end]) {
    const quote = bad + ' to ' + end;
    assert.equal(reviewProposals([{ ...event, start: bad, evidence: quote }], quote)[0].kind, 'task');
  }
  assert.equal(reviewProposals([{ ...event, start: end, end: start }], evidence)[0].kind, 'task');
});

test('rejects unknown tools and malformed responses and deduplicates drafts', () => {
  assert.throws(() => reviewProposals({ actions: [] }, evidence));
  assert.deepEqual(reviewProposals([null, { ...event, kind: 'send' }, { ...event, title: ' ' }], evidence), []);
  assert.deepEqual(reviewProposals([event, { ...event, title: 'PLANNING MEETING ' }], evidence), [event]);
});

test('schema initialization can be repeated and preserves starter tasks and goals', async () => {
  const db = new DatabaseSync(':memory:');
  db.exec("CREATE TABLE tasks(id INTEGER PRIMARY KEY,body TEXT NOT NULL,done INTEGER NOT NULL DEFAULT 0); INSERT INTO tasks(body,done) VALUES ('Existing task',1)");
  const driver = { async execAsync(sql: string) { db.exec(sql); } } as Parameters<typeof initialize>[0];
  await initialize(driver);
  db.exec("INSERT INTO goals(title) VALUES ('A goal')");
  await initialize(driver);
  assert.equal(db.prepare('SELECT done FROM tasks').get()?.done, 1);
  assert.equal(db.prepare('SELECT title FROM goals').get()?.title, 'A goal');
  db.prepare('INSERT INTO meeting_tasks(meeting_key, task_id) VALUES (?, ?)').run('meeting', 1);
  await initialize(driver);
  assert.equal(db.prepare('SELECT task_id FROM meeting_tasks').get()?.task_id, 1);
  db.close();
});

test('an explicit one-line action can be retained as a task when the model yields no draft', () => {
  const note = 'Email Sam the agenda tomorrow';
  assert.deepEqual(directTask(note), { kind: 'task', title: note, evidence: note });
  assert.equal(directTask('When should I email Sam?'), null);
  assert.equal(directTask('Email Sam\nThen call Jordan'), null);
  assert.equal(directTask('Sam emailed the agenda.'), null);
  assert.equal(directTask('Call Sam?'), null);
});

test('goal-linked tasks persist and an invalid goal leaves no partial task', async () => {
  const db = new DatabaseSync(':memory:');
  const sql = {
    async execAsync(statement: string) { db.exec(statement); },
    async getFirstAsync(statement: string, value: number) {
      return db.prepare(statement).get(value) ?? null;
    },
    async runAsync(statement: string, ...params: (number | string)[]) {
      const result = db.prepare(statement).run(...params);
      return { lastInsertRowId: Number(result.lastInsertRowid) };
    },
  };
  const driver = { ...sql, async withExclusiveTransactionAsync(operation: (tx: typeof sql) => Promise<void>) {
    db.exec('BEGIN EXCLUSIVE');
    try {
      await operation(sql);
      db.exec('COMMIT');
    } catch (error) {
      db.exec('ROLLBACK');
      throw error;
    }
  } } as unknown as Parameters<typeof initialize>[0];
  await initialize(driver);
  db.exec("INSERT INTO goals(id, title) VALUES (10, 'Finish project')");
  await insertTask(driver, 'Write draft', 10);
  await insertTask(driver, 'Buy groceries', null);
  await assert.rejects(insertTask(driver, 'Orphan task', 11), /selected goal/);
  const tasks = db.prepare(`
    SELECT tasks.body, goal_tasks.goal_id FROM tasks
    LEFT JOIN goal_tasks ON tasks.id = goal_tasks.task_id ORDER BY tasks.id
  `).all();
  assert.deepEqual(tasks.map(task => [task.body, task.goal_id]), [
    ['Write draft', 10], ['Buy groceries', null],
  ]);
  db.close();
});

const nextEvent = {
  calendarId: 'personal', id: 'review', title: 'Design review', allDay: false,
  startDate: '2027-01-19T13:00:00Z', endDate: '2027-01-19T13:30:00Z',
};

test('next meeting skips all-day and started events and picks the earliest upcoming time', () => {
  const now = Date.parse('2027-01-19T12:15:00Z');
  const past = { ...nextEvent, startDate: '2027-01-19T12:00:00Z' };
  const allDay = { ...nextEvent, allDay: true, startDate: '2027-01-19T12:20:00Z' };
  const later = { ...nextEvent, startDate: '2027-01-19T15:00:00Z' };
  assert.equal(nextMeeting([later, past, allDay, nextEvent], now), nextEvent);
  assert.equal(nextMeeting([past, allDay], now), undefined);
});

test('meeting task keys identify a calendar occurrence rather than a recurring series', () => {
  assert.equal(meetingKey(nextEvent), meetingKey({ ...nextEvent, startDate: new Date(nextEvent.startDate) }));
  assert.notEqual(meetingKey(nextEvent), meetingKey({ ...nextEvent, calendarId: 'work' }));
  assert.notEqual(meetingKey(nextEvent), meetingKey({ ...nextEvent, startDate: '2027-01-26T13:00:00Z' }));
});

test('the draft uses the selected meeting and task, with honest placeholders when context is missing', () => {
  const input = messagePrompt(nextEvent, 'Email Sam the agenda');
  assert.match(input, /Email Sam the agenda/);
  assert.match(input, /Design review/);
  assert.match(input, /Do not invent/);
  assert.match(messageTemplate(nextEvent), /\[Add your message here\]/);
});
