import unittest
from prepare_members import date_value, prepare
import tempfile
from pathlib import Path
class TestPreparation(unittest.TestCase):
    def test_usa_dates(self):
        self.assertEqual(date_value('6152022','%m%d%Y','%Y%m%d'),'20220615')
        self.assertEqual(date_value('1052022','%m%d%Y','%Y%m%d'),'20220105')
    def test_invalid_date(self):
        self.assertEqual(date_value('2021-13-13','%Y-%m-%d','%Y%m%d'),'INVALID:2021-13-13')
    def test_missing_dob(self):
        self.assertEqual(date_value('NULL','%Y-%m-%d','%d%m%Y'),'')
    def test_ind_date(self):
        self.assertEqual(date_value('12/1/1998','%m/%d/%Y','%d%m%Y'),'01121998')
    def test_mapping(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'sample.csv'; p.write_text('ID,Name,TierCode,EnrollmentDate,FlightDate\n1,Example,GLD,6152022,8202022\n')
            r=list(prepare(p,'USA','demo'))[0]
            self.assertEqual((r['country'],r['dob'],r['source_ts']),('USA','',''))
if __name__=='__main__': unittest.main()
