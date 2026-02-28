from setuptools import find_packages, setup

setup(
    name="cleanerr",
    version="1.0.0",
    packages=find_packages(),
    entry_points = {
        'console_scripts': [
            'cleanerr=src.main:main',
        ],
    },
)
