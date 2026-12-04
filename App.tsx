import React, { useEffect, useRef, useState } from 'react';
import { Alert, AppState, BackHandler, KeyboardAvoidingView, Linking, Platform, ScrollView,
  StatusBar, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import { SQLiteProvider, useSQLiteContext } from 'expo-sqlite';
import config from './app.json';
import AI from './modules/pocket-ai';
import { HatchCompanion } from './src/HatchCompanion';
import { NextMeeting } from './src/NextMeeting';
import { confirmEvent, destination, upcoming, type DeviceCalendar, type Event } from './src/calendar';
import { meetingKey, nextMeeting } from './src/meeting';
import { directTask, reviewProposals, type Proposal } from './src/proposals';
import { initialize, insertTask, type Goal, type Task } from './src/storage';
import { Action, Card, Copy, Heading, Selector, TaskRow, Title, palette, styles } from './src/ui';

type Tab = 'today' | 'plan' | 'goals';
type Screen = 'capture' | 'calendar-review' | 'settings';
type PlanSection = 'tasks' | 'calendar';
type CaptureMode = 'find' | 'ask';
type CalendarProposal = Extract<Proposal, { kind: 'calendar' }>;
const tabs = [{ value: 'today', label: 'Today' }, { value: 'plan', label: 'Plan' }, { value: 'goals', label: 'Goals' }] as const;
const planSections = [{ value: 'tasks', label: 'Tasks' }, { value: 'calendar', label: 'Calendar' }] as const;
const captureModes = [{ value: 'find', label: 'Find actions' }, { value: 'ask', label: 'Ask' }] as const;

function Home() {
  const db = useSQLiteContext();
  const operation = useRef(false);
  const calendarRefresh = useRef(0);
  const [tab, setTab] = useState<Tab>('today');
  const [screen, setScreen] = useState<Screen | null>(null);
  const [section, setSection] = useState<PlanSection>('tasks');
  const [mode, setMode] = useState<CaptureMode>('find');
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState('Checking local AI…');
  const [notice, setNotice] = useState('');
  const [error, setError] = useState('');
  const [capture, setCapture] = useState('');
  const [answer, setAnswer] = useState('');
  const [searched, setSearched] = useState(false);
  const [direct, setDirect] = useState(false);
  const [proposals, setProposals] = useState<Proposal[]>([]);
  const [editTitles, setEditTitles] = useState<Record<string, string>>({});
  const [goal, setGoal] = useState('');
  const [selectedGoalId, setSelectedGoalId] = useState<number | null>(null);
  const [task, setTask] = useState('');
  const [addingTask, setAddingTask] = useState(false);
  const [addingGoal, setAddingGoal] = useState(false);
  const [goals, setGoals] = useState<Goal[]>([]);
  const [tasks, setTasks] = useState<Task[]>([]);
  const [events, setEvents] = useState<Event[] | null>(null);
  const [review, setReview] = useState<{ proposal: CalendarProposal; calendar: DeviceCalendar; title: string } | null>(null);

  async function loadLists() {
    const [nextTasks, nextGoals] = await Promise.all([
      db.getAllAsync<Task>(`
        SELECT tasks.*, goal_tasks.goal_id FROM tasks
        LEFT JOIN goal_tasks ON tasks.id = goal_tasks.task_id
        ORDER BY tasks.done, tasks.id DESC
      `),
      db.getAllAsync<Goal>('SELECT * FROM goals ORDER BY done, id DESC'),
    ]);
    setTasks(nextTasks);
    setGoals(nextGoals);
  }

  async function checkAI() {
    try {
      setStatus(await AI?.availability() ?? 'Local AI requires the PocketPet iOS build.');
    } catch (reason) {
      setStatus(String(reason));
    }
  }

  async function refreshUpcoming(requestAccess: boolean) {
    const id = ++calendarRefresh.current;
    try {
      const updated = await upcoming(requestAccess);
      if (id === calendarRefresh.current) setEvents(updated);
    } catch (reason) {
      if (id === calendarRefresh.current) setEvents(null);
      if (requestAccess) throw reason;
    }
  }

  useEffect(() => {
    void checkAI();
    void refreshUpcoming(false);
    void loadLists().catch(reason => setError(String(reason)));
    const listener = AppState.addEventListener('change', state => {
      if (state === 'active') {
        void checkAI();
        if (!operation.current) void refreshUpcoming(false);
      }
    });
    return () => {
      calendarRefresh.current++;
      listener.remove();
    };
  }, [db]);

  function back() {
    if (busy) return;
    if (screen === 'calendar-review') {
      setReview(null);
      setScreen('capture');
    } else {
      setScreen(null);
    }
    setError('');
    setNotice('');
  }

  useEffect(() => {
    if (!screen) return;
    const subscription = BackHandler.addEventListener('hardwareBackPress', () => {
      back();
      return true;
    });
    return () => subscription.remove();
  }, [screen, busy]);

  async function run(action: () => Promise<void>) {
    if (operation.current) return;
    operation.current = true;
    setBusy(true);
    setError('');
    setNotice('');
    try {
      await action();
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : String(reason));
    } finally {
      operation.current = false;
      setBusy(false);
    }
  }

  function changeCapture(value: string) {
    setCapture(value);
    setSearched(false);
    setProposals([]);
    setEditTitles({});
    setAnswer('');
    setDirect(false);
    setNotice('');
    setError('');
  }

  function openCapture(value?: string, goalId: number | null = null) {
    const open = () => {
      if (value !== undefined) {
        changeCapture(value);
        setSelectedGoalId(goalId);
        setMode(value ? 'ask' : 'find');
      }
      setError('');
      setNotice('');
      setScreen('capture');
    };
    if (value !== undefined && capture.trim() && (value !== capture || goalId !== selectedGoalId)) {
      Alert.alert('Replace your draft?', 'Keep your current note or start with the new context.', [
        { text: 'Keep current draft', style: 'cancel', onPress: () => setScreen('capture') },
        { text: 'Replace draft', onPress: open },
      ]);
    } else {
      open();
    }
  }

  function infer() {
    return run(async () => {
      const source = capture.trim();
      if (!AI || !source) return;
      setAnswer('');
      setProposals([]);
      setEditTitles({});
      setDirect(false);
      setSearched(false);
      if (mode === 'ask') {
        setAnswer(await AI.respond(source));
        return;
      }
      const found = reviewProposals(await AI.extract(source), source);
      if (found.length) {
        setProposals(found);
      } else {
        const fallback = directTask(source);
        setProposals(fallback ? [fallback] : []);
        setDirect(!!fallback);
      }
      setSearched(true);
    });
  }

  function removeProposal(proposal: Proposal) {
    setProposals(current => current.filter(item => item !== proposal));
  }

  async function saveCapturedTask(body: string, proposal?: Proposal) {
    await insertTask(db, body.trim(), selectedGoalId);
    if (proposal) {
      removeProposal(proposal);
      if (proposals.length === 1) setSearched(false);
    } else {
      changeCapture('');
    }
    setSelectedGoalId(null);
    if (!proposal || proposals.length === 1) {
      setSection('tasks');
      setTab('plan');
      setScreen(null);
    }
    setNotice('Task saved.');
    await loadLists();
  }

  function toggleTask(item: Task) {
    return run(async () => {
      await db.runAsync('UPDATE tasks SET done = ? WHERE id = ?', item.done ? 0 : 1, item.id);
      await loadLists();
    });
  }

  function prepare(event: Event) {
    openCapture(('How should I prepare for this commitment? ' + (event.title || 'Untitled commitment')).slice(0, 4000));
  }

  const pendingTasks = tasks.filter(taskItem => !taskItem.done);
  const finishedTasks = tasks.filter(taskItem => taskItem.done);
  const meeting = nextMeeting(events ?? [], Date.now());
  const selectedGoal = goals.find(item => item.id === selectedGoalId);
  const modelReady = status === 'available';

  const taskRow = (item: Task) => <TaskRow key={item.id} title={item.body} done={!!item.done}
    detail={goals.find(linked => linked.id === item.goal_id)?.title} disabled={busy}
    onPress={() => toggleTask(item)} />;

  function today() {
    return <>
      <View style={styles.row}>
        <View style={layout.grow}><Copy muted>PocketPet · {config.expo.version}</Copy><Title>Today</Title></View>
        <Action label="Settings" tone="quiet" disabled={busy} onPress={() => setScreen('settings')} />
      </View>
      <Copy muted>{new Date().toLocaleDateString(undefined, { weekday: 'long', month: 'long', day: 'numeric' })}</Copy>
      <HatchCompanion state={busy ? 'working' : 'idle'} />
      <NextMeeting event={meeting} tasks={tasks} aiReady={modelReady} busy={busy} />
      <Action label="Capture a note" tone={meeting ? 'secondary' : 'primary'} disabled={busy} onPress={() => openCapture()} />
      {!meeting && <Card>
        <Heading>Up next</Heading>
        <Copy muted>{events === null ? 'Connect your calendar to see what’s next.' : 'No upcoming timed meetings.'}</Copy>
        {events === null && <Action label="Connect calendar" disabled={busy} onPress={() => run(() => refreshUpcoming(true))} />}
      </Card>}
      {!meeting && !!pendingTasks[0] && <Card><Heading>Next task</Heading>{taskRow(pendingTasks[0])}</Card>}
    </>;
  }

  function plan() {
    return <>
      <View style={styles.row}>
        <Title>Plan</Title>
        {section === 'tasks' && !addingTask && <Action label="Add task" tone="quiet" disabled={busy} onPress={() => setAddingTask(true)} />}
      </View>
      <Selector<PlanSection> choices={planSections} value={section} onChange={setSection} disabled={busy} />
      {section === 'tasks' ? <>
        {addingTask && <Card>
          <Heading>Add task</Heading>
          <TextInput autoFocus value={task} onChangeText={setTask} accessibilityLabel="New task"
            placeholder="Write the next action" placeholderTextColor={palette.muted}
            editable={!busy} maxLength={180} style={styles.field} />
          <Action label="Add task" tone="primary" disabled={busy || !task.trim()} onPress={() => run(async () => {
            await insertTask(db, task.trim(), null);
            setTask('');
            setAddingTask(false);
            setNotice('Task saved.');
            await loadLists();
          })} />
          <Action label="Cancel" tone="quiet" disabled={busy} onPress={() => { setTask(''); setAddingTask(false); }} />
        </Card>}
        <Heading>Open</Heading>
        {pendingTasks.length ? pendingTasks.map(taskRow) : <Copy muted>No open tasks.</Copy>}
        {!!finishedTasks.length && <><Heading>Completed</Heading>{finishedTasks.map(taskRow)}</>}
      </> : <>
        <View style={styles.row}>
          <Heading>Next 7 days</Heading>
          <Action label={events === null ? 'Connect calendar' : 'Refresh'} disabled={busy}
            onPress={() => run(() => refreshUpcoming(true))} />
        </View>
        {events === null && <Copy muted>Calendar access lets PocketPet show upcoming commitments.</Copy>}
        {events?.length === 0 && <Copy muted>No commitments in the next seven days.</Copy>}
        {events?.map(event => (
          <Card key={meetingKey(event)}>
            <Heading>{event.title || 'Untitled commitment'}</Heading>
            <Copy muted>{event.allDay ? 'All day · ' + new Date(event.startDate).toLocaleDateString()
              : new Date(event.startDate).toLocaleString()}</Copy>
            <Action label="Prepare" disabled={busy} onPress={() => prepare(event)} />
          </Card>
        ))}
      </>}
    </>;
  }

  function goalList() {
    return <>
      <View style={styles.row}>
        <Title>Goals</Title>
        {!addingGoal && <Action label="Add goal" tone="quiet" disabled={busy} onPress={() => setAddingGoal(true)} />}
      </View>
      {addingGoal && <Card>
        <Heading>Add goal</Heading>
        <TextInput autoFocus accessibilityLabel="Goal title" value={goal} onChangeText={setGoal} editable={!busy}
          maxLength={180} placeholder="What are you working toward?" placeholderTextColor={palette.muted} style={styles.field} />
        <Action label="Add goal" tone="primary" disabled={busy || !goal.trim()} onPress={() => run(async () => {
          await db.runAsync('INSERT INTO goals(title) VALUES (?)', goal.trim());
          setGoal('');
          setAddingGoal(false);
          await loadLists();
        })} />
        <Action label="Cancel" tone="quiet" disabled={busy} onPress={() => { setGoal(''); setAddingGoal(false); }} />
      </Card>}
      {!goals.length && !addingGoal && <Copy muted>No goals yet.</Copy>}
      {goals.map(item => {
        const linked = tasks.filter(taskItem => taskItem.goal_id === item.id);
        const completed = linked.filter(taskItem => taskItem.done).length;
        return <Card key={item.id}>
          <Heading>{item.title}</Heading>
          <Copy muted>{item.done ? 'Completed' : linked.length ? completed + ' of ' + linked.length + ' tasks complete' : 'No linked tasks yet'}</Copy>
          {!!linked.length && <View accessibilityElementsHidden style={layout.progress}>
            <View style={[layout.progressFill, { width: `${completed / linked.length * 100}%` }]} />
          </View>}
          {linked.map(taskRow)}
          {!item.done && <Action label="Choose next step" disabled={busy} onPress={() =>
            openCapture('Suggest one small next step for this goal: ' + item.title, item.id)} />}
          {!item.done && <Action label="Add a linked task" tone="quiet" disabled={busy} onPress={() => openCapture('', item.id)} />}
          <Action label={item.done ? 'Reopen goal' : 'Complete goal'} tone="quiet" disabled={busy} onPress={() => run(async () => {
            await db.runAsync('UPDATE goals SET done = ? WHERE id = ?', item.done ? 0 : 1, item.id);
            if (selectedGoalId === item.id) setSelectedGoalId(null);
            await loadLists();
          })} />
        </Card>;
      })}
    </>;
  }

  function captureView() {
    const hasResult = proposals.length > 0 || !!answer;
    return <>
      <Action label="Back" tone="quiet" disabled={busy} onPress={back} />
      <Title>{proposals.length ? 'Review actions' : 'Capture'}</Title>
      {selectedGoal && <Card>
        <Copy muted>Next task for {selectedGoal.title}</Copy>
        <Action label="Clear goal link" tone="quiet" disabled={busy} onPress={() => setSelectedGoalId(null)} />
      </Card>}
      {!hasResult && <>
        <Selector<CaptureMode> choices={captureModes} value={mode} onChange={setMode} disabled={busy} />
        <TextInput value={capture} onChangeText={changeCapture} accessibilityLabel="Note or question"
          placeholder="Type or paste a note" placeholderTextColor={palette.muted} keyboardAppearance="dark"
          editable={!busy} maxLength={4000} multiline style={[styles.field, styles.editor]} />
        <Copy muted>{modelReady ? 'Processed on this iPhone.' : 'On-device AI unavailable. You can still save a task.'}</Copy>
        {searched && <Card><Heading>No clear action found</Heading><Copy muted>Edit the note or save it as a task.</Copy></Card>}
        <Action label={mode === 'find' ? 'Find actions' : 'Ask PocketPet'} tone={searched ? 'secondary' : 'primary'} disabled={busy || !modelReady || !capture.trim()} onPress={infer} />
        <Action label="Save note as task" tone={searched || !modelReady ? 'primary' : 'quiet'}
          disabled={busy || !capture.trim()} onPress={() => run(() => saveCapturedTask(capture))} />
      </>}
      {!!answer && <Card>
        <Heading>Answer</Heading>
        <Copy selectable>{answer}</Copy>
        <Action label="Save answer as task" tone="primary" disabled={busy} onPress={() => run(() => saveCapturedTask(answer))} />
        <Action label="Return to note" tone="quiet" disabled={busy} onPress={() => setAnswer('')} />
      </Card>}
      {direct && proposals.length > 0 && <Copy muted>Prepared directly from your note.</Copy>}
      {proposals.map(proposal => {
        const title = editTitles[proposal.title] ?? proposal.title;
        return <Card key={proposal.title}>
          <Copy muted>From your note</Copy>
          <Copy selectable>{proposal.evidence}</Copy>
          <TextInput accessibilityLabel="Draft action title" value={title} editable={!busy}
            maxLength={180} style={styles.field} keyboardAppearance="dark"
            onChangeText={value => setEditTitles(current => ({ ...current, [proposal.title]: value }))} />
          {proposal.kind === 'calendar' && <Action label="Review calendar event" tone="primary" disabled={busy || !title.trim()}
            onPress={() => run(async () => {
              setReview({ proposal, title: title.trim(), calendar: await destination() });
              setScreen('calendar-review');
            })} />}
          <Action label="Save as task" tone={proposal.kind === 'task' ? 'primary' : 'secondary'} disabled={busy || !title.trim()}
            onPress={() => run(() => saveCapturedTask(title, proposal))} />
          <Action label="Dismiss suggestion" tone="quiet" disabled={busy} onPress={() => removeProposal(proposal)} />
        </Card>;
      })}
      {!!proposals.length && <Action label="Return to note" tone="quiet" disabled={busy} onPress={() => {
        setProposals([]);
        setSearched(false);
      }} />}
    </>;
  }

  function calendarReview() {
    if (!review) return null;
    return <>
      <Action label="Back to review" tone="quiet" disabled={busy} onPress={back} />
      <Title>Review calendar event</Title>
      <Card>
        <Copy muted>Title</Copy><Heading>{review.title}</Heading>
        <Copy muted>Starts</Copy><Copy>{new Date(review.proposal.start).toLocaleString()}</Copy>
        <Copy muted>Ends</Copy><Copy>{new Date(review.proposal.end).toLocaleString()}</Copy>
        <Copy muted>Time zone</Copy><Copy>{Intl.DateTimeFormat().resolvedOptions().timeZone || 'Device time zone'}</Copy>
        <Copy muted>Calendar</Copy><Copy>{review.calendar.title} · iOS default</Copy>
      </Card>
      <Action label="Confirm and add event" tone="primary" disabled={busy} onPress={() => run(async () => {
        const calendar = await destination();
        if (calendar.id !== review.calendar.id) throw new Error('Your default calendar changed. Go back and review the destination again.');
        await confirmEvent(calendar.id, review.title, review.proposal.start, review.proposal.end);
        removeProposal(review.proposal);
        if (proposals.length === 1) setSearched(false);
        setReview(null);
        setScreen('capture');
        setNotice('Event added.');
        await refreshUpcoming(false);
      })} />
      <Action label="Cancel" tone="quiet" disabled={busy} onPress={back} />
    </>;
  }

  function settings() {
    return <>
      <Action label="Back to Today" tone="quiet" disabled={busy} onPress={back} />
      <Title>Settings</Title>
      <Card><Heading>On-device AI</Heading><Copy>{modelReady ? 'Ready' : status}</Copy>
        <Action label="Check availability" disabled={busy} onPress={() => run(checkAI)} /></Card>
      <Card><Heading>Calendar</Heading><Copy>{events === null ? 'Disconnected or unavailable' : 'Access enabled'}</Copy>
        <Action label="Open iPhone Settings" disabled={busy} onPress={() => run(() => Linking.openSettings())} /></Card>
      <Card><Heading>Privacy</Heading><Copy>Notes are processed on this iPhone. Events use your default iOS calendar.</Copy></Card>
      <Copy muted>PocketPet {config.expo.version} · build {config.expo.ios.buildNumber}</Copy>
    </>;
  }

  return <SafeAreaView style={layout.root}>
    <StatusBar barStyle="light-content" />
    <KeyboardAvoidingView style={layout.fill} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
      <ScrollView key={screen ?? tab} contentContainerStyle={layout.content} keyboardShouldPersistTaps="handled">
        {busy && <Text accessibilityLiveRegion="polite" style={styles.muted}>Working…</Text>}
        {!!error && <Text accessibilityRole="alert" style={styles.alert}>{error}</Text>}
        {!!notice && <Text accessibilityLiveRegion="polite" style={styles.body}>{notice}</Text>}
        {screen === 'capture' ? captureView()
          : screen === 'settings' ? settings()
          : screen === 'calendar-review' ? calendarReview()
          : tab === 'today' ? today() : tab === 'plan' ? plan() : goalList()}
      </ScrollView>
      {!screen && <View style={layout.nav}>
        <Selector<Tab> choices={tabs} value={tab} disabled={busy} onChange={value => {
          setTab(value);
          setNotice('');
          setError('');
        }} />
      </View>}
    </KeyboardAvoidingView>
  </SafeAreaView>;
}

export default function App() {
  return <SafeAreaProvider><SQLiteProvider databaseName="pocketpet.db" onInit={initialize}><Home /></SQLiteProvider></SafeAreaProvider>;
}

const layout = StyleSheet.create({
  root: { flex: 1, backgroundColor: palette.canvas },
  fill: { flex: 1 },
  grow: { flex: 1 },
  content: { padding: 20, gap: 16 },
  nav: { paddingHorizontal: 16, paddingTop: 6, paddingBottom: 8, backgroundColor: palette.canvas },
  progress: { height: 7, borderRadius: 4, backgroundColor: palette.line, overflow: 'hidden' },
  progressFill: { height: 7, backgroundColor: palette.accent },
});
