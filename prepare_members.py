import csv
import argparse
from datetime import datetime
from pathlib import Path

SCHEMAS = {
 'IND': ('ID','Name','DOB','TierCode','EnrollmentDate','Flight Date','%m/%d/%Y'),
 'AUS': ('Unique ID','Member Name','Date of Birth','Tier Type','Date of Enrollment','Date of Flight','%Y-%m-%d'),
 'USA': ('ID','Name',None,'TierCode','EnrollmentDate','FlightDate','%m%d%Y'),
}
FIELDS = ['batch_id','source_ts','source_file','row_num','member_name','member_id','enrollment_date','last_flight_date','tier_code','agent_name','state','country','post_code','dob','is_active']
def date_value(value, fmt, output):
    value = (value or '').strip()
    if value.upper() in ('','NULL'): return ''
    try:
        if fmt == '%m%d%Y':
            value = value.zfill(8)
        return datetime.strptime(value,fmt).strftime(output)
    except ValueError:
        return 'INVALID:' + value

def prepare(path, country, batch, source_ts=''):
    key,name,dob,tier,enroll,flight,fmt = SCHEMAS[country]
    with open(path,encoding='utf-8-sig',newline='') as f:
        for n,r in enumerate(csv.DictReader(f),2):
            yield dict(zip(FIELDS,[batch,source_ts,Path(path).name,n,r[name],r[key],date_value(r[enroll],fmt,'%Y%m%d'),date_value(r[flight],fmt,'%Y%m%d'),r[tier],'','',country,'',date_value(r.get(dob),fmt,'%d%m%Y'),'']))

def main():
    p=argparse.ArgumentParser(); p.add_argument('country',choices=SCHEMAS); p.add_argument('input'); p.add_argument('output'); p.add_argument('--batch',required=True); p.add_argument('--source-ts',default=''); a=p.parse_args()
    with open(a.output,'w',newline='',encoding='utf-8') as f:
        w=csv.DictWriter(f,fieldnames=FIELDS); w.writeheader(); w.writerows(prepare(a.input,a.country,a.batch,a.source_ts))
if __name__=='__main__': main()
