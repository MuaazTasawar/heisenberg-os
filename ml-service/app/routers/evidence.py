from fastapi import APIRouter

from app.models.schemas import EvidenceIn, EvidenceSummary
from app.services.dea_agent import summarize_evidence

router = APIRouter()


@router.post("", response_model=EvidenceSummary)
def analyze_evidence(data: EvidenceIn):
    """The DEA's evidence file on one empire, from all its evidence: strongest sources first."""
    return summarize_evidence(data.empire_id, ((i.source, i.weight, i.kind) for i in data.items))
