#!/usr/bin/env python

# Copyright (c) 2018-2019 Intel Corporation
#
# This work is licensed under the terms of the MIT license.
# For a copy, see <https://opensource.org/licenses/MIT>.

"""
This module contains the result gatherer and write for CARLA scenarios.
It shall be used from the ScenarioManager only.
"""

from __future__ import print_function

import time
from pathlib import Path


class ResultOutputProvider(object):

    """
    This module contains the _result gatherer and write for CARLA scenarios.
    It shall be used from the ScenarioManager only.
    """

    def __init__(self, data, global_result, current_stats_record, run_name):
        """
        - data contains all scenario-related information
        - global_result is overall pass/fail info
        """
        self._data = data
        self._global_result = global_result
        self._stats = current_stats_record

        self._start_time = time.strftime('%Y-%m-%d %H:%M:%S',
                                         time.localtime(self._data.start_system_time))
        self._end_time = time.strftime('%Y-%m-%d %H:%M:%S',
                                       time.localtime(self._data.end_system_time))

        output_table = self.create_output_text(run_name)
        print(output_table)

    def create_output_text(self, run_name):
        """
        Creates the output message
        """

        # Use CWD instead of absolute path; ensure logs dir exists
        logs_dir = Path.cwd() / "results" / "logs"
        logs_dir.mkdir(parents=True, exist_ok=True)
        csv_path = logs_dir / f"{run_name}.csv"

        write_header = not csv_path.exists()

        next_row = '\n'+self._data.scenario_tree.name+','+self._global_result+','\
            +str(self._stats.scores['score_composed'])+','+ str(self._stats.scores['score_route']) +','+ str(self._stats.scores['score_penalty']*100)+','

        for criterion in self._data.scenario.get_criteria():
            if criterion.name == "InRouteTest" or criterion.name == "AgentBlockedTest":
                if(criterion.test_status == "SUCCESS"):
                    next_row += '1,'
                else:
                    next_row += '0,'
            else:
                next_row += str(criterion.actual_value) + ','

        next_row += str(round(self._data.scenario_duration_system, 2)) + ','
        next_row += str(round(self._data.scenario_duration_game, 2))

        if(write_header):
            header = "Name,Result,Composite Score,Route Score,Penalty Score,"
            for criterion in self._data.scenario.get_criteria():
                header+=criterion.name+","
            header+="Duration (System Time),Duration (Game Time)"
            next_row = header + next_row

        with open(csv_path, 'a') as csvfile:
            csvfile.write(next_row)

        return next_row