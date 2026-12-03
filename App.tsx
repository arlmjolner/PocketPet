import React, { useEffect, useRef, useState } from 'react';
import { AppState, Button, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import { SQLiteProvider, useSQLiteContext } from 'expo-sqlite';
import AI from './modules/pocket-ai';
import { HatchCompanion } from './src/HatchCompanion';
import { NextMeeting } from './src/NextMeeting';
import { nextMeeting } from './src/meeting';
import { confirmEvent, destination, upcoming, type DeviceCalendar, type Event } from './src/calendar';
import { directTask, reviewProposals, type Proposal } from './src/proposals';
import { initialize, insertTask, type Goal, type Task } from './src/storage';

function Home() {
  const db = useSQLiteContext();
  const lock = useRef(false);
  const calendarRefresh = useRef(0);
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState('Checking local AI…');
  const [message, setMessage] = useState('');
  const [capture, setCapture] = useState('');
  const [answer, setAnswer] = useState('');
  const [proposals, setProposals] = useState<Proposal[]>([]);
  const [goal, setGoal] = useState('');
  const [selectedGoalId, setSelectedGoalId] = useState<number | null>(null);
  const [task, setTask] = useState('');
  const [goals, setGoals] = useState<Goal[]>([]);
  const [tasks, setTasks] = useState<Task[]>([]);
  const [events, setEvents] = useState<Event[] | null>(null);
  const [review, setReview] = useState<{
    proposal: Extract<Proposal, { kind: 'calendar' }>;
    calendar: DeviceCalendar;
  } | null>(null);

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
      setStatus(await AI?.availability() ?? 'Local AI requires the PocketPet iOS development build');
    } catch (error) {
      setStatus(String(error));
    }
  }

  async function refreshUpcoming(requestAccess: boolean) {
    const refresh = ++calendarRefresh.current;
    try {
      const next = await upcoming(requestAccess);
      if (refresh === calendarRefresh.current) setEvents(next);
    } catch (error) {
      if (refresh === calendarRefresh.current) setEvents(null);
      if (requestAccess) throw error;
    }
  }

  useEffect(() => {
    void checkAI();
    void refreshUpcoming(false);
    void loadLists().catch(error => setMessage(String(error)));
    const listener = AppState.addEventListener('change', state => {
      if (state === 'active') {
        void checkAI();
        if (!lock.current) void refreshUpcoming(false);
      }
    });
    return () => {
      calendarRefresh.current++;
      listener.remove();
    };
  }, [db]);

  async function run(operation: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setMessage('');
    try {
      await operation();
    } catch (error) {
      setMessage(String(error));
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }

  function removeProposal(proposal: Proposal) {
    setProposals(current => current.filter(item => item !== proposal));
  }

  async function addTask(body: string, proposal?: Proposal) {
    await insertTask(db, body.trim(), selectedGoalId);
    setSelectedGoalId(null);
    if (proposal) removeProposal(proposal);
    else setTask('');
    await loadLists();
  }

  function changeCapture(value: string) {
    setCapture(value);
    setProposals([]);
    setReview(null);
    setAnswer('');
  }

  function infer(extract: boolean) {
    return run(async () => {
      const source = capture.trim();
      if (!AI || !source) return;
      setReview(null);
      setAnswer('');
      setProposals([]);
      if (extract) {
        const next = reviewProposals(await AI.extract(source), source);
        if (next.length) {
          setProposals(next);
        } else {
          const direct = directTask(source);
          setProposals(direct ? [direct] : []);
          setMessage(direct ? 'Prepared a task directly from your note.' : 'No actionable proposal found.');
        }
      } else {
        setAnswer(await AI.respond(source));
      }
    });
  }

  const selectedGoal = goals.find(item => item.id === selectedGoalId);

  return (
    <SafeAreaView style={styles.root}>
      <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
        <Text accessibilityRole="header" style={styles.title}>PocketPet</Text>
        <NextMeeting event={nextMeeting(events ?? [], Date.now())} tasks={tasks}
          aiReady={status === 'available'} busy={busy} />
        <HatchCompanion state={busy ? "working" : review ? "confirm" : proposals.length ? "review" : "idle"} />
        <Text>On-device AI: {status}</Text>
        <Button title="Check AI availability" onPress={checkAI} disabled={busy} />
        {busy && <Text accessibilityLiveRegion="polite">Working…</Text>}
        {!!message && <Text accessibilityLiveRegion="polite" selectable>{message}</Text>}

        <Text accessibilityRole="header" style={styles.heading}>Upcoming commitments</Text>
        <Button title="Load the next seven days" disabled={busy}
          onPress={() => run(() => refreshUpcoming(true))} />
        {events?.length === 0 && <Text>No upcoming commitments found.</Text>}
        {events?.map(event => (
          <View key={event.id + event.startDate} style={styles.card}>
            <Text>{event.title || 'Untitled commitment'}</Text>
            <Text>{event.allDay ? 'All day · ' + new Date(event.startDate).toLocaleDateString()
              : new Date(event.startDate).toLocaleString()}</Text>
            <Button title="Draft a preparation question" disabled={busy} onPress={() => {
              changeCapture(
                ('How should I prepare for this commitment? ' + (event.title || 'Untitled commitment')).slice(0, 4000)
              );
            }} />
          </View>
        ))}

        <Text accessibilityRole="header" style={styles.heading}>Capture or ask</Text>
        {selectedGoal && <View style={styles.card}>
          <Text>Next task for {selectedGoal.title}</Text>
          <Button title="Clear goal selection" onPress={() => setSelectedGoalId(null)} disabled={busy} />
        </View>}
        <TextInput accessibilityLabel="Capture or ask" value={capture} onChangeText={changeCapture}
          editable={!busy} maxLength={4000} multiline style={[styles.input, styles.capture]}
          placeholder="Paste a note or write a question" />
        <View style={styles.row}>
          <Button title="Find actions" onPress={() => infer(true)}
            disabled={busy || status !== 'available' || !capture.trim()} />
          <Button title="Ask PocketPet" onPress={() => infer(false)}
            disabled={busy || status !== 'available' || !capture.trim()} />
        </View>
        {!!capture.trim() && <Button title="Save note as task" disabled={busy}
          onPress={() => run(async () => {
            await insertTask(db, capture.trim(), selectedGoalId);
            setSelectedGoalId(null);
            changeCapture('');
            setMessage('Task saved.');
            await loadLists();
          })} />}
        {!!answer && <View style={styles.card}>
          <Text selectable>{answer}</Text>
          <Button title="Save answer as task" disabled={busy} onPress={() => run(async () => {
            await insertTask(db, answer.trim(), selectedGoalId);
            setSelectedGoalId(null);
            setAnswer('');
            await loadLists();
          })} />
        </View>}
        {proposals.map(proposal => (
          <View key={proposal.title} style={styles.card}>
            <Text style={styles.strong}>{proposal.title}</Text>
            <Text selectable>Source: {proposal.evidence}</Text>
            {proposal.kind === 'calendar' && <>
              <Text>{new Date(proposal.start).toLocaleString()} to {new Date(proposal.end).toLocaleString()}</Text>
              <Button title="Review calendar event" disabled={busy}
                onPress={() => run(async () => setReview({ proposal, calendar: await destination() }))} />
            </>}
            {review?.proposal === proposal && (
              <View style={styles.card}>
                <Text>Write to {review.calendar.title}. Times above use this device’s time zone.</Text>
                <Button title="Confirm and add event" disabled={busy} onPress={() => run(async () => {
                  const { proposal: event, calendar } = review;
                  await confirmEvent(calendar.id, event.title, event.start, event.end);
                  setReview(null);
                  removeProposal(proposal);
                  setMessage('Event added.');
                  await refreshUpcoming(false);
                })} />
                <Button title="Cancel review" disabled={busy} onPress={() => setReview(null)} />
              </View>
            )}
            <Button title="Save as task" disabled={busy}
              onPress={() => run(async () => {
                if (review?.proposal === proposal) setReview(null);
                await addTask(proposal.title, proposal);
              })} />
            <Button title="Dismiss" disabled={busy} onPress={() => {
              if (review?.proposal === proposal) setReview(null);
              removeProposal(proposal);
            }} />
          </View>
        ))}

        <Text accessibilityRole="header" style={styles.heading}>Goals</Text>
        <TextInput accessibilityLabel="Goal title" value={goal} onChangeText={setGoal}
          editable={!busy} maxLength={180} placeholder="What are you working toward?" style={styles.input} />
        <Button title="Add goal" disabled={busy || !goal.trim()} onPress={() => run(async () => {
          await db.runAsync('INSERT INTO goals(title) VALUES (?)', goal.trim());
          setGoal('');
          await loadLists();
        })} />
        {goals.map(item => {
          const linked = tasks.filter(task => task.goal_id === item.id);
          const completed = linked.filter(task => task.done).length;
          return <View key={item.id} style={styles.card}>
            <Text>{item.done ? 'Completed · ' : ''}{item.title}</Text>
            {!!linked.length && <Text>{completed} of {linked.length} linked tasks complete</Text>}
            <Button title={item.done ? 'Reopen goal' : 'Complete goal'} disabled={busy}
              onPress={() => run(async () => {
                await db.runAsync('UPDATE goals SET done = ? WHERE id = ?', item.done ? 0 : 1, item.id);
                if (selectedGoalId === item.id) setSelectedGoalId(null);
                await loadLists();
              })} />
            {!item.done && <Button title="Link next task to this goal" disabled={busy || selectedGoalId === item.id}
              onPress={() => setSelectedGoalId(item.id)} />}
            {!item.done && <Button title="Draft a next-step question" disabled={busy} onPress={() => {
              setSelectedGoalId(item.id);
              changeCapture('Suggest one small next step for this goal: ' + item.title);
            }} />}
          </View>;
        })}

        <Text accessibilityRole="header" style={styles.heading}>Tasks</Text>
        {selectedGoal && <Text>New task will be linked to {selectedGoal.title}.</Text>}
        <TextInput accessibilityLabel="Task title" value={task} onChangeText={setTask}
          editable={!busy} maxLength={180} placeholder="Add a next action" style={styles.input} />
        <Button title="Add task" disabled={busy || !task.trim()} onPress={() => run(() => addTask(task))} />
        {tasks.map(item => (
          <View key={item.id} style={styles.card}>
            <Text>{item.done ? 'Completed · ' : ''}{item.body}</Text>
            {item.goal_id !== null && <Text>{goals.find(goal => goal.id === item.goal_id)?.title}</Text>}
            <Button title={item.done ? 'Reopen task' : 'Complete task'} disabled={busy}
              onPress={() => run(async () => {
                await db.runAsync('UPDATE tasks SET done = ? WHERE id = ?', item.done ? 0 : 1, item.id);
                await loadLists();
              })} />
          </View>
        ))}
      </ScrollView>
    </SafeAreaView>
  );
}

export default function App() {
  return (
    <SafeAreaProvider>
      <SQLiteProvider databaseName="pocketpet.db" onInit={initialize}>
        <Home />
      </SQLiteProvider>
    </SafeAreaProvider>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: '#f5f0e5' },
  content: { padding: 20, gap: 12 },
  title: { fontSize: 32, fontWeight: '700', color: '#303a2d' },
  heading: { fontSize: 22, fontWeight: '600', color: '#303a2d', marginTop: 12 },
  strong: { fontWeight: '600' },
  input: { backgroundColor: 'white', borderRadius: 12, padding: 14 },
  capture: { minHeight: 100, textAlignVertical: 'top' },
  row: { flexDirection: 'row', flexWrap: 'wrap', gap: 12 },
  card: { backgroundColor: 'white', padding: 14, borderRadius: 12, gap: 6 },
});

