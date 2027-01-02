#!/usr/bin/env python3
"""Tests for review/checks/exceptions.py and for the lines in review/checks/exceptions.tsv. They need nothing but Python."""
import re
import sys
import tempfile
import unittest
from pathlib import Path

CHECKS = Path(__file__).resolve().parents[1] / 'checks'
sys.dont_write_bytecode = True
sys.path.insert(0, str(CHECKS))
from exceptions import CHECK_NAMES, Hit, Line, Refused, fit, kinds_of, load


def line(text, script='a', number=1):
    return Line('guard', script, text, 'why', '#1', number)


class Load(unittest.TestCase):
    def load(self, text, check='guard'):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, 'exceptions.tsv')
            path.write_text(text, encoding='utf-8')
            return load(str(path), check)

    def refused(self, text, *words):
        with self.assertRaises(Refused) as caught:
            self.load(text)
        for word in words:
            self.assertIn(word, str(caught.exception))

    def test_only_the_lines_of_that_check(self):
        text = '# guard\tnot\ta\tline\t#0\nguard\thooks\tgit x\twhy\t#1\nguard-texts\tdocs/x.md\ty\twhy\t#2\nfailing-calls\tverify-pick\tjq “z”\twhy not\t#3\n'
        self.assertEqual(self.load(text), [Line('guard', 'hooks', 'git x', 'why', '#1', 2)])
        self.assertEqual(self.load(text, 'guard-texts'), [Line('guard-texts', 'docs/x.md', 'y', 'why', '#2', 3)])
        self.assertEqual(self.load(text, 'failing-calls'), [Line('failing-calls', 'verify-pick', 'jq “z”', 'why not', '#3', 4)])

    def test_no_lines(self):
        self.assertEqual(self.load(''), [])
        self.assertEqual(self.load('# a comment\n'), [])

    def test_no_line_break_at_the_end(self):
        self.assertEqual(len(self.load('guard\thooks\tgit x\twhy\t#1')), 1)

    def test_a_wrong_number_of_columns(self):
        self.refused('# a comment\nguard\thooks\tgit x\twhy\n', 'line 2', '4', '5')
        self.refused('guard\thooks\tgit\tx\twhy\t#1\n', 'line 1', '6', '5')

    def test_an_empty_column(self):
        for reason in ('', ' '):
            self.refused('guard\thooks\tgit x\t%s\t#1\n' % reason, 'line 1', 'reason')
        # An empty text is part of every text, so it would excuse everything.
        self.refused('guard\thooks\t\twhy\t#1\n', 'line 1', 'text')

    def test_an_unknown_check(self):
        self.refused('gaurd\thooks\tgit x\twhy\t#1\n', 'line 1', '"gaurd"', *CHECK_NAMES)

    def test_the_file_in_the_repo(self):
        for check in CHECK_NAMES:
            load(str(CHECKS / 'exceptions.tsv'), check)
        first = (CHECKS / 'exceptions.tsv').read_text(encoding='utf-8').splitlines()[0]
        self.assertTrue(re.match("# .*guard's header", first), first)


class Fit(unittest.TestCase):
    one, same_kind, other_kind = Hit('a', 'short', 'git x -n'), Hit('a', 'short', 'git y -n'), Hit('a', 'long', 'git x --quick')

    def test_a_line_excuses_the_hits_of_one_kind(self):
        self.assertEqual(fit([line('-n')], [self.one, self.other_kind, self.same_kind]), ([self.other_kind], [], []))

    def test_another_script(self):
        lines = [line('-n', script='b')]
        self.assertEqual(fit(lines, [self.one]), ([self.one], lines, []))

    def test_a_line_that_fits_nothing(self):
        lines = [line('-n'), line('-m', number=2)]
        self.assertEqual(fit(lines, [self.one]), ([], lines[1:], []))

    def test_a_line_that_fits_two_kinds_excuses_none(self):
        lines = [line('git x')]
        self.assertEqual(fit(lines, [self.one, self.other_kind]), ([self.one, self.other_kind], [], lines))

    def test_the_kinds_of_a_line(self):
        hits = [self.one, self.other_kind, self.same_kind, Hit('b', 'elsewhere', 'git x')]
        self.assertEqual(kinds_of(line('git x'), hits), ['long', 'short'])
        self.assertEqual(kinds_of(line('-n'), hits), ['short'])
        self.assertEqual(kinds_of(line('-m'), hits), [])

    def test_two_lines_for_one_hit(self):
        self.assertEqual(fit([line('-n'), line('git x -n', number=2)], [self.one]), ([], [], []))

    def test_a_text_of_a_tsv_is_the_whole_cell(self):
        cell, longer = Hit('x.tsv', 'git x', 'git x'), Hit('x.tsv', 'git x', 'git x; git y')
        texts = Line('guard-texts', 'x.tsv', 'git x', 'why', '#1', 1)
        self.assertEqual(fit([texts], [cell, longer]), ([longer], [], []))
        self.assertEqual(fit([texts], [longer]), ([longer], [texts], []))

    def test_a_text_of_another_file_is_a_part(self):
        for name in ('x.md', 'xtsv'):
            hits = [Hit(name, 'git x', 'git x'), Hit(name, 'git x', 'git x; git y')]
            self.assertEqual(fit([Line('guard-texts', name, 'git x', 'why', '#1', 1)], hits), ([], [], []))

    def test_no_lines(self):
        self.assertEqual(fit([], [self.one]), ([self.one], [], []))


if __name__ == '__main__':
    unittest.main()
