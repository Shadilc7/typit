import { useState, useCallback, useRef, useEffect, useLayoutEffect } from 'react';
import { sound } from '../../services/sound';

/* ─── Types ─── */
export interface TypingStats {
  wpm: number;
  accuracy: number;
  correctChars: number;
  totalKeystrokes: number;
  errorCount: number;
  elapsedSeconds: number;
  charsPerSecond: number;
}

export interface TypingEngineState {
  /** The target snippet text */
  snippet: string;
  /** Current cursor position in the snippet */
  currentIndex: number;
  /** Array of character statuses: 'untyped' | 'correct' | 'incorrect' */
  charStatuses: CharStatus[];
  /** Whether the user has started typing */
  isStarted: boolean;
  /** Whether the user has completed the snippet */
  isFinished: boolean;
  /** Live stats */
  stats: TypingStats;
  /** The character the user typed at each position (for showing wrong chars) */
  typedChars: (string | null)[];
}

export type CharStatus = 'untyped' | 'correct' | 'incorrect';

export interface TypingEngineActions {
  /** Process a key press event */
  handleKeyDown: (e: React.KeyboardEvent) => void;
  /** Reset the engine with a new snippet */
  reset: (newSnippet?: string) => void;
}

export type UseTypingEngineReturn = TypingEngineState & TypingEngineActions;

interface TypingProgress {
  currentIndex: number;
  totalKeystrokes: number;
  errorIndices: number[];
  incorrectChar: string | null;
}

function loadProgress(storageKey: string, snippetLength: number): TypingProgress | null {
  try {
    const progress: TypingProgress | null = JSON.parse(sessionStorage.getItem(storageKey) ?? 'null');
    if (!progress) return null;
    const { currentIndex, totalKeystrokes, errorIndices, incorrectChar } = progress;
    if (!Number.isInteger(currentIndex) || currentIndex < 0 || currentIndex > snippetLength ||
        !Number.isSafeInteger(totalKeystrokes) || totalKeystrokes < Math.max(1, currentIndex) ||
        !Array.isArray(errorIndices) || errorIndices.length > totalKeystrokes - currentIndex ||
        !errorIndices.every(index => Number.isInteger(index) && index >= 0 && index < snippetLength)) {
      return null;
    }
    if (incorrectChar !== null &&
        (typeof incorrectChar !== 'string' || incorrectChar.length !== 1 || !errorIndices.includes(currentIndex))) {
      return null;
    }
    return progress;
  } catch {
    // A malformed checkpoint or unavailable storage leaves a fresh typing session.
    return null;
  }
}

/* ─── Helper: compute stats ─── */
function computeStats(
  startTime: number | null,
  endTime: number | null,
  correctChars: number,
  totalKeystrokes: number,
  errorIndices: Set<number>,
): TypingStats {
  if (startTime === null) {
    return {
      wpm: 0,
      accuracy: 100,
      correctChars: 0,
      totalKeystrokes: 0,
      errorCount: 0,
      elapsedSeconds: 0,
      charsPerSecond: 0,
    };
  }

  const now = endTime ?? performance.now();
  const elapsedMs = now - startTime;
  const elapsedSeconds = elapsedMs / 1000;
  const elapsedMinutes = elapsedMs / 60000;

  // WPM = (correct characters / 5) / elapsed minutes
  // Guard against division by zero in the first instant
  const wpm = elapsedMinutes > 0.001
    ? (correctChars / 5) / elapsedMinutes
    : 0;

  // Accuracy = correct keystrokes / total keystrokes
  const accuracy = totalKeystrokes > 0
    ? (correctChars / totalKeystrokes) * 100
    : 100;

  const charsPerSecond = elapsedSeconds > 0.1
    ? correctChars / elapsedSeconds
    : 0;

  return {
    wpm: Math.round(wpm * 10) / 10,
    accuracy: Math.round(accuracy * 10) / 10,
    correctChars,
    totalKeystrokes,
    errorCount: errorIndices.size,
    elapsedSeconds: Math.round(elapsedSeconds * 10) / 10,
    charsPerSecond: Math.round(charsPerSecond * 10) / 10,
  };
}

/* ─── Hook ─── */
export function useTypingEngine(
  initialSnippet: string, serverStartTime?: number, progressKey?: string
): UseTypingEngineReturn {
  const [savedProgress] = useState(() => progressKey ? loadProgress(progressKey, initialSnippet.length) : null);
  const initialIndex = savedProgress?.currentIndex ?? 0;
  const initialTotal = savedProgress?.totalKeystrokes ?? 0;
  const initiallyFinished = savedProgress !== null && initialIndex === initialSnippet.length;
  const [snippet, setSnippet] = useState(initialSnippet);
  const [currentIndex, setCurrentIndex] = useState(initialIndex);
  const [charStatuses, setCharStatuses] = useState<CharStatus[]>(
    () => Array.from({ length: initialSnippet.length }, (_, index) => {
      if (index < initialIndex) return 'correct';
      return index === initialIndex && savedProgress?.incorrectChar ? 'incorrect' : 'untyped';
    })
  );
  const [typedChars, setTypedChars] = useState<(string | null)[]>(
    () => Array.from({ length: initialSnippet.length }, (_, index) => {
      if (index < initialIndex) return initialSnippet[index];
      return index === initialIndex ? savedProgress?.incorrectChar ?? null : null;
    })
  );
  const [isStarted, setIsStarted] = useState(savedProgress !== null);
  const [isFinished, setIsFinished] = useState(initiallyFinished);

  // Use refs for values that change on every keystroke but shouldn't trigger re-renders
  const correctCharsRef = useRef(initialIndex);
  const totalKeystrokesRef = useRef(initialTotal);
  const errorIndicesRef = useRef(new Set(savedProgress?.errorIndices));
  const startTimeRef = useRef(savedProgress ? serverStartTime ?? performance.now() : null);
  const endTimeRef = useRef(initiallyFinished ? performance.now() : null);

  // Expose as state for rendering (updated on each keystroke)
  const [stats, setStats] = useState<TypingStats>(() =>
    computeStats(startTimeRef.current, endTimeRef.current, initialIndex, initialTotal, errorIndicesRef.current)
  );

  const totalKeystrokes = stats.totalKeystrokes;
  const incorrectChar = typedChars[currentIndex] ?? null;
  useLayoutEffect(() => {
    if (!progressKey) return;
    try {
      if (totalKeystrokes === 0) {
        sessionStorage.removeItem(progressKey);
        return;
      }
      const progress: TypingProgress = {
        currentIndex, totalKeystrokes, errorIndices: [...errorIndicesRef.current], incorrectChar
      };
      sessionStorage.setItem(progressKey, JSON.stringify(progress));
    } catch {
      // Typing can continue when storage is blocked or full.
    }
  }, [progressKey, currentIndex, totalKeystrokes, incorrectChar]);

  const updateStats = useCallback(() => {
    setStats(computeStats(
      startTimeRef.current,
      endTimeRef.current,
      correctCharsRef.current,
      totalKeystrokesRef.current,
      errorIndicesRef.current,
    ));
  }, []);

  useEffect(() => {
    if (!isStarted || isFinished) return;
    const timer = setInterval(updateStats, 100);
    return () => clearInterval(timer);
  }, [isStarted, isFinished, updateStats]);

  const handleKeyDown = useCallback((e: React.KeyboardEvent) => {
    // Ignore if finished or if it's a modifier key
    if (isFinished) return;
    if (e.metaKey || e.ctrlKey || e.altKey) return;

    // Prevent default for Tab to avoid losing focus
    if (e.key === 'Tab') {
      e.preventDefault();
    }

    // Ignore non-character keys except Backspace, Tab, and Enter
    if (e.key.length > 1 && e.key !== 'Backspace' && e.key !== 'Tab' && e.key !== 'Enter') return;

    // Prevent paste
    if ((e.ctrlKey || e.metaKey) && e.key === 'v') {
      e.preventDefault();
      return;
    }

    // Start timer on first keystroke
    if (!isStarted) {
      startTimeRef.current = serverStartTime ?? performance.now();
      setIsStarted(true);
    }

    if (e.key === 'Backspace') {
      totalKeystrokesRef.current++;

      // Case 1: Clear error at current index if currently incorrect
      if (charStatuses[currentIndex] === 'incorrect') {
        setCharStatuses(prev => {
          const next = [...prev];
          next[currentIndex] = 'untyped';
          return next;
        });
        setTypedChars(prev => {
          const next = [...prev];
          next[currentIndex] = null;
          return next;
        });
        updateStats();
        return;
      }

      // Case 2: Step back to previous character
      if (currentIndex > 0) {
        const newIndex = currentIndex - 1;
        // If the char we're going back to was correct, decrement correct count
        if (charStatuses[newIndex] === 'correct') {
          correctCharsRef.current--;
        }

        setCharStatuses(prev => {
          const next = [...prev];
          next[newIndex] = 'untyped';
          return next;
        });
        setTypedChars(prev => {
          const next = [...prev];
          next[newIndex] = null;
          return next;
        });
        setCurrentIndex(newIndex);
      }
      updateStats();
      return;
    }

    // Strict Mode Guard: If current character is incorrect, require Backspace before typing again
    if (charStatuses[currentIndex] === 'incorrect') {
      totalKeystrokesRef.current++;
      errorIndicesRef.current.add(currentIndex);
      sound.playError();
      updateStats();
      return;
    }

    // Handle Tab and Enter keys
    const typedKey = e.key === 'Tab' ? '\t' : e.key === 'Enter' ? '\n' : e.key;
    const expectedChar = snippet[currentIndex];

    // Don't go beyond the snippet
    if (currentIndex >= snippet.length) return;

    totalKeystrokesRef.current++;

    const isCorrect = typedKey === expectedChar;

    if (isCorrect) {
      correctCharsRef.current++;
      sound.playKeyPress();
      setCharStatuses(prev => {
        const next = [...prev];
        next[currentIndex] = 'correct';
        return next;
      });
      setTypedChars(prev => {
        const next = [...prev];
        next[currentIndex] = typedKey;
        return next;
      });

      const newIndex = currentIndex + 1;
      setCurrentIndex(newIndex);

      // Check for completion (guaranteed 100% correct in strict mode)
      if (newIndex === snippet.length) {
        endTimeRef.current = performance.now();
        setIsFinished(true);
        sound.playVictory();
      }
    } else {
      errorIndicesRef.current.add(currentIndex);
      sound.playError();
      setCharStatuses(prev => {
        const next = [...prev];
        next[currentIndex] = 'incorrect';
        return next;
      });
      setTypedChars(prev => {
        const next = [...prev];
        next[currentIndex] = typedKey;
        return next;
      });
    }

    updateStats();
  }, [snippet, currentIndex, isStarted, isFinished, charStatuses, updateStats, serverStartTime]);

  const reset = useCallback((newSnippet?: string) => {
    const text = newSnippet ?? snippet;
    setSnippet(text);
    setCurrentIndex(0);
    setCharStatuses(new Array(text.length).fill('untyped'));
    setTypedChars(new Array(text.length).fill(null));
    setIsStarted(false);
    setIsFinished(false);
    correctCharsRef.current = 0;
    totalKeystrokesRef.current = 0;
    errorIndicesRef.current = new Set();
    startTimeRef.current = null;
    endTimeRef.current = null;
    setStats(computeStats(null, null, 0, 0, new Set()));
  }, [snippet]);

  return {
    snippet,
    currentIndex,
    charStatuses,
    typedChars,
    isStarted,
    isFinished,
    stats,
    handleKeyDown,
    reset,
  };
}
