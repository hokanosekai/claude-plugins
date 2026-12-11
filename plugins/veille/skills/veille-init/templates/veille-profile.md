---
title: Veille relevance profile
created: "{{date}}"
updated: "{{date}}"
type: {{note_type}}
description: What deserves a note, what is presented without being dug, what is noise. Read by the /veille scoring.
tags: [veille, relevance]
---

# Veille relevance profile

Read by `/veille` at every scoring. Regenerate with `/veille-init --profile-only`.

## Stack and terrain

{{terrain}}

## Target

{{target}}

## High relevance (dig, vault note)

{{high}}

## Also relevant, non-tech (present, do not dig)

{{medium}}

## Noise (low relevance)

{{low}}

## Weight per topic (indicative)

| Topic | Weight |
|-------|--------|
{{topic_weights}}

## Source languages

{{languages}}
