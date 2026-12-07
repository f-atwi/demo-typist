import importlib.util, os, re, subprocess, sys, tempfile, unittest

PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "typist.py")


def load(state):
    os.environ["DEMO_TYPIST_STATE"] = state
    spec = importlib.util.spec_from_file_location("typist", PATH)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class TypistTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.state = os.path.join(self.tmp.name, "state")

    def test_parse_segments(self):
        t = load(self.state)
        self.assertEqual(
            [k for k, _ in t.parse("git clo{tab}--bra{{url}}")],
            ["text", "tab", "text", "paste"])
        self.assertEqual(t.parse("a{{u}}{tab2}{comment}"),
                         [("text", "a"), ("paste", "u"), ("tab2", ""), ("comment", "")])

    def test_dry_run_prints_timing(self):
        env = dict(os.environ, TYPIST_DRY="1", DEMO_TYPIST_STATE=self.state)
        out = subprocess.run([sys.executable, PATH, "ls -l"], env=env,
                             capture_output=True, text=True).stdout.strip()
        self.assertRegex(out, r"^\d+\.\ds for 5 chars$")

    def test_pid_file_removed_after_run(self):
        env = dict(os.environ, TYPIST_DRY="1", DEMO_TYPIST_STATE=self.state)
        subprocess.run([sys.executable, PATH, "x"], env=env, check=True)
        self.assertTrue(os.path.isdir(self.state))
        self.assertFalse(os.path.exists(os.path.join(self.state, "typist.pid")))

    def test_pause_flag_path_uses_state_env(self):
        t = load(self.state)
        self.assertEqual(t.PAUSE_FLAG, os.path.join(self.state, "paused"))

    def test_sigterm_removes_pid_file_and_exits_143(self):
        import signal, time
        os.makedirs(self.state)
        open(os.path.join(self.state, "paused"), "w").close()
        env = {k: v for k, v in os.environ.items() if k != "TYPIST_DRY"}
        env["DEMO_TYPIST_STATE"] = self.state
        pidf = os.path.join(self.state, "typist.pid")
        proc = subprocess.Popen([sys.executable, PATH, "x"], env=env)
        for _ in range(100):
            if os.path.exists(pidf): break
            time.sleep(0.05)
        self.assertTrue(os.path.exists(pidf))
        proc.send_signal(signal.SIGTERM)
        self.assertEqual(proc.wait(timeout=5), 143)
        self.assertFalse(os.path.exists(pidf))


if __name__ == "__main__":
    unittest.main()
