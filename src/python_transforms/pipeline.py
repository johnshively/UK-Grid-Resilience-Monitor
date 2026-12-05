"""Pipeline registration.

Maestro discovers this module via the ``transforms.pipelines`` entry point
in ``pyproject.toml``. ``Pipeline.discover_transforms(<module>)`` walks every
``@transform.*.using``-decorated function it finds and adds it to the
pipeline. New modules added under ``datasets`` are picked up automatically.
"""

from transforms.api import Pipeline

from python_transforms import datasets

my_pipeline = Pipeline()
my_pipeline.discover_transforms(datasets)
